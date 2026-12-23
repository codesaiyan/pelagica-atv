import Clocks
import CoreGraphics
import Foundation
import ImageIO
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct ScrubPreviewTests {
    private func dummyImage() throws -> CGImage {
        let context = try #require(CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        return try #require(context.makeImage())
    }

    @Test func cacheHitReturnsCacheImage() async throws {
        let provider = ScrubPreviewProvider()
        let image = try dummyImage()
        var cacheCalls = 0
        provider.configure(extractor: nil, cacheThumbnail: { _, _ in
            cacheCalls += 1
            return image
        }, enabled: true)
        let result = await provider.resolveThumbnail(seconds: 10)
        #expect(result != nil)
        #expect(cacheCalls == 1)
    }

    @Test func cacheMissWithNoExtractorYieldsNil() async throws {
        let provider = ScrubPreviewProvider()
        provider.configure(extractor: nil, cacheThumbnail: { _, _ in nil }, enabled: true)
        let result = await provider.resolveThumbnail(seconds: 10)
        #expect(result == nil)
    }

    @Test func serverSourceTakesPrecedence() async throws {
        let provider = ScrubPreviewProvider()
        let image = try dummyImage()
        var serverCalls = 0
        provider.configure(serverThumbnail: { _ in
            serverCalls += 1
            return image
        }, enabled: true)
        let result = await provider.resolveThumbnail(seconds: 10)
        #expect(result != nil)
        #expect(serverCalls == 1)
    }

    @Test func resetClearsCacheSource() async throws {
        let provider = ScrubPreviewProvider()
        var cacheCalls = 0
        provider.configure(extractor: nil, cacheThumbnail: { _, _ in
            cacheCalls += 1
            return try? self.dummyImage()
        }, enabled: true)
        provider.reset()
        let result = await provider.resolveThumbnail(seconds: 10)
        #expect(result == nil)
        #expect(cacheCalls == 0)
    }

    @Test func restingKnobRefinesCoarseFrame() async throws {
        let clock = TestClock()
        let provider = ScrubPreviewProvider(clock: clock)
        let coarse = try dummyImage()
        let exact = try dummyImage()
        var refinedAt: [Double] = []
        provider.configure(
            extractor: nil,
            cacheThumbnail: { _, _ in coarse },
            refinedThumbnail: { seconds, _, _ in
                refinedAt.append(seconds)
                return exact
            },
            enabled: true
        )
        provider.refineDelay = .milliseconds(20)
        provider.update(fraction: 0.5, durationSeconds: 100)
        await clock.advance(by: .milliseconds(60))
        #expect(await eventually { provider.previewImage === coarse })
        await clock.advance(by: .milliseconds(20))
        #expect(await eventually { provider.previewImage === exact })
        #expect(refinedAt == [50])
    }

    @Test func movingKnobSkipsRefinement() async throws {
        let clock = TestClock()
        let provider = ScrubPreviewProvider(clock: clock)
        let coarse = try dummyImage()
        var refineCalls = 0
        provider.configure(
            extractor: nil,
            cacheThumbnail: { _, _ in coarse },
            refinedThumbnail: { _, _, _ in
                refineCalls += 1
                return nil
            },
            enabled: true
        )
        provider.refineDelay = .seconds(10)
        provider.update(fraction: 0.2, durationSeconds: 100)
        await clock.advance(by: .milliseconds(60))
        #expect(await eventually { provider.previewImage === coarse })
        provider.update(fraction: 0.3, durationSeconds: 100)
        provider.clear()
        await clock.advance(by: .milliseconds(100))
        #expect(refineCalls == 0)
        #expect(provider.previewImage === coarse)
    }

    @Test func refinementNeedsResidentCoarseFrameAndKeepsItOnMiss() async throws {
        let clock = TestClock()
        let provider = ScrubPreviewProvider(clock: clock)
        let coarse = try dummyImage()
        var refined: [Double] = []
        provider.configure(
            extractor: nil,
            cacheThumbnail: { seconds, _ in seconds < 60 ? coarse : nil },
            refinedThumbnail: { seconds, _, _ in
                refined.append(seconds)
                return nil
            },
            enabled: true
        )
        provider.refineDelay = .milliseconds(20)
        provider.update(fraction: 0.75, durationSeconds: 100)
        await clock.advance(by: .milliseconds(60))
        #expect(refined.isEmpty)
        provider.update(fraction: 0.25, durationSeconds: 100)
        await clock.advance(by: .milliseconds(60))
        #expect(await eventually { provider.previewImage === coarse })
        await clock.advance(by: .milliseconds(20))
        #expect(await eventually { refined == [25] })
        #expect(provider.previewImage === coarse)
    }

    @Test func serverTrickplayPublishesWithoutWaitingForKnobToRest() async throws {
        let provider = ScrubPreviewProvider()
        let image = try dummyImage()
        var asked: [Double] = []
        provider.configure(serverThumbnail: { seconds in
            asked.append(seconds)
            return image
        }, enabled: true)
        for step in 0..<10 {
            provider.update(fraction: Float(step) / 10, durationSeconds: 100)
            try? await Task.sleep(for: .milliseconds(16))
        }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(asked.count >= 5)
        #expect(provider.previewImage != nil)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}

@Suite("Trickplay tile store")
@MainActor
struct TrickplayTileStoreTests {
    private func info() -> TrickplayInfoDto {
        TrickplayInfoDto(
            height: 2,
            interval: 1000,
            thumbnailCount: 12,
            tileHeight: 2,
            tileWidth: 2,
            width: 2
        )
    }

    private func sprite() throws -> Data {
        let context = try #require(CGContext(
            data: nil,
            width: 4,
            height: 4,
            bitsPerComponent: 8,
            bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            data,
            "public.jpeg" as CFString,
            1,
            nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0

        func bump() {
            lock.lock()
            value += 1
            lock.unlock()
        }

        var count: Int {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }

    private func store(
        fetches: Counter,
        delay: Duration = .zero,
        missing: Bool = false,
        failFirst: Bool = false,
        sheetLimit: Int = 3,
        clock: any Clock<Duration> = ContinuousClock(),
        run: String = UUID().uuidString
    ) throws -> TrickplayTileStore {
        let tiles = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["2": info()]]),
            mediaSourceID: "s",
            targetWidth: 2
        ))
        let sprite = try sprite()
        return TrickplayTileStore(
            tileSet: tiles,
            tileURL: { Self.sheetURL(run: run, index: $0) },
            sheetLimit: sheetLimit,
            clock: clock,
            fetch: { _ in
                fetches.bump()
                if delay > .zero { try? await Task.sleep(for: delay) }
                if failFirst && fetches.count == 1 { return nil }
                return missing ? nil : sprite
            }
        )
    }

    private static func sheetURL(run: String, index: Int) -> URL? {
        URL(string: "https://jf.test/\(run)/\(index).jpg")
    }

    @Test func decodedSheetsStayBounded() async throws {
        let fetches = Counter()
        let tiles = try store(fetches: fetches, sheetLimit: 2)
        for second in stride(from: 0.0, through: 11.0, by: 4.0) {
            _ = await tiles.thumbnail(seconds: second)
        }
        #expect(tiles.decodedSheetCount == 2)
        tiles.close()
        #expect(tiles.decodedSheetCount == 0)
    }

    @Test func missingSpriteIsNotRetriedAtOnce() async throws {
        let fetches = Counter()
        let tiles = try store(fetches: fetches, missing: true)
        for _ in 0..<10 { #expect(await tiles.thumbnail(seconds: 0) == nil) }
        #expect(fetches.count == 1)
    }

    @Test func missingSpriteRetriesAfterClockAdvance() async throws {
        let clock = TestClock()
        let fetches = Counter()
        let tiles = try store(fetches: fetches, failFirst: true, clock: clock)
        let first = await tiles.thumbnail(seconds: 0)
        #expect(first == nil)
        let blocked = await tiles.thumbnail(seconds: 0)
        #expect(blocked == nil)
        #expect(fetches.count == 1)
        await clock.advance(by: .seconds(10))
        var image: CGImage?
        for _ in 0..<100 {
            image = await tiles.thumbnail(seconds: 0)
            if image != nil { break }
            await Task.yield()
        }
        #expect(image != nil)
        #expect(fetches.count == 2)
    }

    @Test func spriteIsDownloadedOnceForConcurrentPositions() async throws {
        let fetches = Counter()
        let tiles = try store(fetches: fetches, delay: .milliseconds(50))
        async let first = tiles.thumbnail(seconds: 0)
        async let second = tiles.thumbnail(seconds: 1)
        async let third = tiles.thumbnail(seconds: 3)
        let images = await [first, second, third]
        #expect(images.allSatisfy { $0?.width == 2 })
        #expect(fetches.count == 1)
    }

    @Test func movingScrubDoesNotCancelDownload() async throws {
        let fetches = Counter()
        let tiles = try store(fetches: fetches, delay: .milliseconds(50))
        let first = Task { await tiles.thumbnail(seconds: 0) }
        try await Task.sleep(for: .milliseconds(10))
        first.cancel()
        _ = await first.value
        #expect(await tiles.thumbnail(seconds: 2) != nil)
        #expect(fetches.count == 1)
    }

    @Test func prefetchFetchesEverySpriteOnce() async throws {
        let fetches = Counter()
        let tiles = try store(fetches: fetches)
        tiles.prefetch(after: .zero) { 5 }
        while tiles.storedTileCount < 3 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(tiles.storedTileCount == 3)
        #expect(fetches.count == 3)
        _ = await tiles.thumbnail(seconds: 9)
        #expect(fetches.count == 3)
    }

    @Test func closeStopsPrefetchAndDropsBytes() async throws {
        let clock = TestClock()
        let fetches = Counter()
        let tiles = try store(fetches: fetches, clock: clock)
        tiles.prefetch(after: .milliseconds(50)) { 0 }
        tiles.close()
        await clock.advance(by: .milliseconds(120))
        #expect(fetches.count == 0)
        #expect(tiles.storedTileCount == 0)
    }

    @Test func trickplaySessionBypassesURLCache() {
        #expect(HTTPCaching.trickplayConfiguration.urlCache == nil)
        #expect(HTTPCaching.trickplayConfiguration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test func downloadRejectsTruncatedSpriteAndDropsCachedCopy() async throws {
        let full = try sprite()
        let truncated = Data(full.dropLast(2))
        let url = try #require(Self.sheetURL(run: "download", index: 0))
        let request = URLRequest(url: url)
        TrickplayDownloadMockURLProtocol.response = (200, truncated)
        defer { TrickplayDownloadMockURLProtocol.response = nil }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TrickplayDownloadMockURLProtocol.self]
        configuration.urlCache = URLCache(memoryCapacity: 1_000_000, diskCapacity: 0)
        let session = URLSession(configuration: configuration)
        let cache = try #require(session.configuration.urlCache)
        let response = try #require(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "image/jpeg"]
        ))
        cache.storeCachedResponse(CachedURLResponse(response: response, data: truncated), for: request)

        #expect(await TrickplayTileStore.download(url, using: session) == nil)
        #expect(cache.cachedResponse(for: request) == nil)
        #expect(await TrickplayTileStore.download(url, using: session) == nil)
    }
}

private class TrickplayDownloadMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var response: (Int, Data)?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let (status, data) = Self.response else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://jf.test")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "image/jpeg"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
