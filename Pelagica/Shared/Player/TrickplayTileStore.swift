//
//  TrickplayTileStore.swift
//  Pelagica
//

import CoreGraphics
import Foundation
import ImageIO

/// Jellyfin trickplay sprites for one playback session.
///
/// The bytes of every sprite are fetched in the background a few seconds into playback, nearest the
/// playhead first, so a scrub only decodes. A sprite is downloaded once and decoded once, and a scrub
/// that moves on does not cancel either: otherwise a fast swipe cancels every download and the
/// preview stays empty until the finger rests.
@MainActor
final class TrickplayTileStore {
    typealias Fetch = @Sendable (URL) async -> Data?

    /// Compressed sprites kept for the session. A 320 px sprite is some 3200 x 1800 and 300 to 800 KB,
    /// so this holds a feature film's whole set; past it, the rest is fetched when a scrub reaches it.
    nonisolated static let byteBudget = 24_000_000

    private let tileSet: TrickplayTileSet
    private let tileURL: (Int) -> URL?
    private let fetch: Fetch
    private let clock: any Clock<Duration>
    private var bytes: [Int: Data] = [:]
    private var storedBytes = 0
    private var downloads: [Int: Task<Data?, Never>] = [:]
    private var decodes: [Int: Task<CGImage?, Never>] = [:]
    private var prefetchTask: Task<Void, Never>?
    private var isClosed = false
    /// Decoded sheets, most recently used last. A sheet is some 23 MB decoded, so these live here and
    /// not in the shared image cache, where a scrub would evict screen artwork. A scrub needs the sheet
    /// under the knob and its neighbour.
    private var sheets: [(index: Int, image: CGImage)] = []
    nonisolated static let decodedSheetLimit = 3
    private let sheetLimit: Int
    /// Sprites that came back empty, and their retry timers. A server still generating trickplay
    /// answers 404 for the later ones, and a hold-scan asks every 80 ms.
    private var failed: Set<Int> = []
    private var retryTasks: [Int: Task<Void, Never>] = [:]
    private let retryAfter: Duration

    init(
        tileSet: TrickplayTileSet,
        tileURL: @escaping (Int) -> URL?,
        retryAfter: Duration = .seconds(10),
        sheetLimit: Int = TrickplayTileStore.decodedSheetLimit,
        clock: any Clock<Duration> = ContinuousClock(),
        fetch: @escaping Fetch = TrickplayTileStore.download
    ) {
        self.retryAfter = retryAfter
        self.sheetLimit = sheetLimit
        self.tileSet = tileSet
        self.tileURL = tileURL
        self.clock = clock
        self.fetch = fetch
    }

    /// The thumbnail at `seconds`, cropped out of its sprite. Nil when the sprite cannot be had.
    func thumbnail(seconds: Double) async -> CGImage? {
        guard let placement = tileSet.tile(forSeconds: seconds),
              let url = tileURL(placement.tileIndex) else { return nil }
        let sheet: CGImage
        if let cached = resident(placement.tileIndex) {
            sheet = cached
        } else {
            guard let decoded = await self.sheet(placement.tileIndex, url: url) else { return nil }
            sheet = decoded
        }
        return Self.crop(sheet, to: placement.crop)
    }

    /// Fetches every sprite's bytes after `delay`, nearest `position()` first, one at a time so it
    /// stays out of the way of the stream beside it. Stops at `byteBudget`.
    func prefetch(after delay: Duration = .seconds(3), position: @escaping () -> Double) {
        prefetchTask?.cancel()
        let clock = self.clock
        prefetchTask = Task { [weak self] in
            try? await clock.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            for index in self.tileSet.tileOrder(nearestTo: position()) {
                guard !Task.isCancelled, !self.isClosed, self.storedBytes < Self.byteBudget else { return }
                guard let url = self.tileURL(index) else { continue }
                // A sprite that came back but was not kept did not fit; the rest would not either.
                if await self.data(index, url: url) != nil, self.bytes[index] == nil { return }
            }
        }
    }

    /// Session teardown: stops the prefetch and every download, and drops the bytes.
    func close() {
        isClosed = true
        prefetchTask?.cancel()
        prefetchTask = nil
        downloads.values.forEach { $0.cancel() }
        downloads.removeAll()
        decodes.removeAll()
        sheets.removeAll()
        retryTasks.values.forEach { $0.cancel() }
        retryTasks.removeAll()
        failed.removeAll()
        bytes.removeAll()
        storedBytes = 0
    }

    var storedTileCount: Int { bytes.count }
    var decodedSheetCount: Int { sheets.count }

    private func resident(_ index: Int) -> CGImage? {
        guard let position = sheets.firstIndex(where: { $0.index == index }) else { return nil }
        let entry = sheets.remove(at: position)
        sheets.append(entry)
        return entry.image
    }

    private func keep(_ image: CGImage, as index: Int) {
        guard !isClosed else { return }
        sheets.removeAll { $0.index == index }
        sheets.append((index, image))
        if sheets.count > sheetLimit { sheets.removeFirst(sheets.count - sheetLimit) }
    }

    private func sheet(_ index: Int, url: URL) async -> CGImage? {
        if let running = decodes[index] { return await running.value }
        let task = Task { [weak self] () -> CGImage? in
            guard let self, let data = await self.data(index, url: url) else { return nil }
            guard let image = await Self.decode(data) else { return nil }
            self.keep(image, as: index)
            return image
        }
        decodes[index] = task
        let image = await task.value
        decodes[index] = nil
        return image
    }

    private func data(_ index: Int, url: URL) async -> Data? {
        if let stored = bytes[index] { return stored }
        if failed.contains(index) { return nil }
        if let running = downloads[index] { return await running.value }
        let fetch = fetch
        let task = Task { await fetch(url) }
        downloads[index] = task
        let data = await task.value
        downloads[index] = nil
        if data == nil, !isClosed {
            failed.insert(index)
            scheduleRetry(for: index)
        } else {
            failed.remove(index)
        }
        if let data, !isClosed, bytes[index] == nil, storedBytes + data.count <= Self.byteBudget {
            bytes[index] = data
            storedBytes += data.count
        }
        return data
    }

    private func scheduleRetry(for index: Int) {
        let clock = self.clock
        let retryAfter = self.retryAfter
        retryTasks[index]?.cancel()
        retryTasks[index] = Task { [weak self] in
            try? await clock.sleep(for: retryAfter)
            guard !Task.isCancelled else { return }
            self?.failed.remove(index)
            self?.retryTasks[index] = nil
        }
    }

    @concurrent nonisolated private static func decode(_ data: Data) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }

    nonisolated private static func crop(_ sheet: CGImage, to rect: CGRect) -> CGImage? {
        guard rect.maxX <= CGFloat(sheet.width), rect.maxY <= CGFloat(sheet.height) else { return nil }
        return sheet.cropping(to: rect)
    }

    @concurrent nonisolated static func download(_ url: URL) async -> Data? {
        await download(url, using: HTTPCaching.trickplaySession)
    }

    @concurrent nonisolated static func download(_ url: URL, using session: URLSession) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }
        guard ImagePayload.isComplete(data) else {
            session.configuration.urlCache?.removeCachedResponse(for: request)
            return nil
        }
        return data
    }
}
