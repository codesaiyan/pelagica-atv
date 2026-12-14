//
//  ImageCache.swift
//  Pelagica
//

import Foundation
import LRUCache
import UIKit

/// Decoded artwork held in memory. A card that scrolls back into view draws from here, so it
/// needs no request and does not flash a placeholder.
final class ImageMemoryCache: @unchecked Sendable {
    static let shared = ImageMemoryCache()

    /// Eviction order is the library's: least recently used goes first, so a memory warning keeps
    /// the cards just scrolled past. Its own pressure handler would empty the cache, and we trim to
    /// half instead, so it is switched off.
    private var cache = LRUCache<URL, UIImage>(
        totalCostLimit: ImageMemoryCache.costLimit,
        clearsOnMemoryPressure: false
    )
    private let lock = NSLock()
    private var hitCount = 0
    private var missCount = 0
    private var evictionCount = 0

    /// Sodalite's budget: 75 MB per GB of RAM, between 150 MB and 300 MB. The budget is a share
    /// of what jetsam allows the process, not of the whole RAM.
    static var costLimit: Int {
        let gigabytes = (Double(ProcessInfo.processInfo.physicalMemory) / Double(1 << 30)).rounded()
        let budget = Int(gigabytes) * 75_000_000
        return min(max(budget, 150_000_000), 300_000_000)
    }

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil
        ) { [weak self] _ in
            // Half, not all: the screen that is up keeps its newest cards.
            self?.trim(toFraction: 0.5)
        }
    }

    nonisolated var residentCount: Int {
        cache.count
    }

    nonisolated var counters: (hits: Int, misses: Int, evictions: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (hitCount, missCount, evictionCount)
    }

    nonisolated func image(for url: URL) -> UIImage? {
        guard let image = cache.value(forKey: url) else {
            lock.lock()
            missCount += 1
            lock.unlock()
            return nil
        }
        lock.lock()
        hitCount += 1
        lock.unlock()
        return image
    }

    nonisolated func store(_ image: UIImage, for url: URL) {
        // A store that does not grow the count dropped something to make room. Counted so a
        // prefetch that thrashes shows up in Settings. Approximate: a store that replaces an image
        // already held is read as one eviction.
        let before = cache.count
        cache.setValue(image, forKey: url, cost: Self.cost(of: image))
        if cache.count < before + 1 {
            lock.lock()
            evictionCount += 1
            lock.unlock()
        }
    }

    nonisolated func clear() {
        cache.removeAll()
        lock.lock()
        hitCount = 0
        missCount = 0
        evictionCount = 0
        lock.unlock()
    }

    /// Drops the least recently used pictures until the held cost is under `fraction` of the
    /// budget. Lowering the limit evicts at once; raising it back leaves the rest in place.
    nonisolated func trim(toFraction fraction: Double) {
        let full = Self.costLimit
        cache.totalCostLimit = Int(Double(full) * fraction)
        cache.totalCostLimit = full
    }

    /// Decoded size: width × height × scale² × 4 bytes (RGBA8).
    private static func cost(of image: UIImage) -> Int {
        let scale = image.scale
        return Int(image.size.width * scale * image.size.height * scale) * 4
    }
}

/// The four corner colours of an artwork, in the order top left, top right, bottom right, bottom
/// left. A detail page paints its background from them, so the page carries the title's palette.
nonisolated enum ArtworkCorners {
    static func colors(of image: UIImage) -> [UIColor] {
        guard let cgImage = image.cgImage else { return [] }
        let width = 4
        let height = 4
        let bytesPerPixel = 4
        var data = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        guard let context = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerPixel * width,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        func color(x: Int, y: Int) -> UIColor {
            let offset = (y * width + x) * bytesPerPixel
            return UIColor(
                red: CGFloat(data[offset]) / 255,
                green: CGFloat(data[offset + 1]) / 255,
                blue: CGFloat(data[offset + 2]) / 255,
                alpha: 1
            )
        }

        return [
            color(x: 0, y: height - 1),
            color(x: width - 1, y: height - 1),
            color(x: width - 1, y: 0),
            color(x: 0, y: 0),
        ]
    }
}

enum ImageLoader {
    /// A request that names the image `tag` names its content, so a stored copy is taken as it is.
    nonisolated private static func isContentAddressed(_ url: URL) -> Bool {
        guard url.path.contains("/Images/"),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return false }
        return items.contains { $0.name == "tag" && !($0.value ?? "").isEmpty }
    }

    /// One download per URL: a prefetch and a visible card that ask together share one task, and a
    /// cancelled asker does not cancel the work the other one still wants.
    nonisolated static func load(_ url: URL) async -> UIImage? {
        if let cached = ImageMemoryCache.shared.image(for: url) { return cached }
        return await InFlight.shared.image(for: url) { await fetch(url) }
    }

    /// `@concurrent` keeps this off the main actor. Under approachable concurrency a plain
    /// `nonisolated async` function runs on the caller's actor, and the caller is the main actor.
    @concurrent nonisolated static func fetch(_ url: URL) async -> UIImage? {
        if let cached = ImageMemoryCache.shared.image(for: url) { return cached }

        // A download cut short (the carousel moved on) can leave half an image in the disk cache.
        // A tagged URL answers from that copy on every later ask, so one broken entry would hide
        // the picture for good. A payload that will not decode is dropped and asked for again.
        for attempt in 0..<2 {
            var request = URLRequest(url: url)
            if isContentAddressed(url) {
                request.cachePolicy = attempt == 0 ? .returnCacheDataElseLoad : .reloadIgnoringLocalCacheData
            }
            do {
                let (data, response) = try await HTTPCaching.imageSession.data(for: request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    return nil
                }
                // A half-written file decodes fine with empty lower rows, so the bytes are checked
                // against the format's own end marker before they are trusted.
                if ImagePayload.isComplete(data), let image = await decode(data, maxPixel: requestedSize(url)) {
                    // Stored before the caller can be cancelled: the bytes are paid for, so a
                    // cancelled task must not throw them away.
                    ImageMemoryCache.shared.store(image, for: url)
                    return image
                }
                HTTPCaching.imageSession.configuration.urlCache?.removeCachedResponse(for: request)
            } catch {
                return nil
            }
        }
        return nil
    }

    /// The picture is drawn at the size the URL asked for. The server here ignores that parameter
    /// and sends the original (a 4K backdrop for a 1920 request, 33 MB once decoded), so the size
    /// is applied at decode time instead.
    nonisolated private static func requestedSize(_ url: URL) -> Int? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let numbers = items
            .filter { $0.name == "fillWidth" || $0.name == "maxWidth" || $0.name == "fillHeight" || $0.name == "maxHeight" }
            .compactMap { $0.value.flatMap(Int.init) }
        return numbers.max()
    }

    /// Decodes and decompresses now, so the first draw does not drop a frame. Without
    /// `preparingForDisplay` the decode happens later, on the render thread.
    @concurrent nonisolated private static func decode(_ data: Data, maxPixel: Int?) async -> UIImage? {
        // An animated picture keeps its frames; a thumbnail would keep only the first.
        if let maxPixel,
           let source = CGImageSourceCreateWithData(data as CFData, nil),
           CGImageSourceGetCount(source) == 1
        {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel
            ]
            if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return UIImage(cgImage: thumbnail)
            }
        }

        guard let image = UIImage(data: data) else { return nil }
        image.preparingForDisplay()
        return image
    }
}

/// Holds one task per URL while it runs.
private actor InFlight {
    static let shared = InFlight()

    private var tasks: [URL: Task<UIImage?, Never>] = [:]

    func image(for url: URL, start: @escaping @Sendable () async -> UIImage?) async -> UIImage? {
        if let running = tasks[url] { return await running.value }
        let task = Task { await start() }
        tasks[url] = task
        let image = await task.value
        tasks[url] = nil
        return image
    }
}
