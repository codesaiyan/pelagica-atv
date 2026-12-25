import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Hero artwork", .serialized)
struct HeroArtworkTests {
    private func makeClient() -> JellyfinClient {
        JellyfinClient(configuration: .init(
            url: URL(string: "https://example.test")!,
            accessToken: "token",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        ))
    }

    @Test func backdropSourcePrefersBackdropThenPrimary() {
        var item = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        item.imageTags = ["Primary": "primary-tag"]
        let primary = HeroArtwork.backdropSource(for: item)
        #expect(primary?.itemID == "movie-1")
        #expect(primary?.type == .primary)
        #expect(primary?.tag == "primary-tag")

        item.backdropImageTags = ["backdrop-tag"]
        let backdrop = HeroArtwork.backdropSource(for: item)
        #expect(backdrop?.type == .backdrop)
        #expect(backdrop?.tag == "backdrop-tag")

        let noImages = BaseItemDto(id: "movie-2", name: "Movie", type: .movie)
        #expect(HeroArtwork.backdropSource(for: noImages) == nil)
    }

    @Test func itemURLsUseScreenSize() throws {
        let client = makeClient()
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        movie.imageTags = ["Logo": "logo-tag", "Primary": "primary-tag"]
        movie.backdropImageTags = ["backdrop-tag"]
        let urls = HeroArtwork.urls(for: movie, client: client, size: .home)
        let backdrop = try #require(urls.backdrop)
        #expect(backdrop.absoluteString.contains("/Items/movie-1/Images/Backdrop"))
        #expect(backdrop.absoluteString.contains("fillWidth=1920"))
        #expect(backdrop.absoluteString.contains("fillHeight=1080"))
        let logo = try #require(urls.logo)
        #expect(logo.absoluteString.contains("/Items/movie-1/Images/Logo"))
        #expect(logo.absoluteString.contains("fillWidth=800"))
        #expect(HeroArtwork.urls(for: nil, client: client, size: .home).key == "none|none")
        #expect(HeroArtwork.urls(for: movie, client: nil, size: .home).key == "none|none")
    }

    @Test func detailAndHomeUseSameSizes() {
        #expect(HeroArtwork.Size.home == HeroArtwork.Size.detail)
    }

    @Test func logoTrimRemovesTransparentEdges() async throws {
        let width = 10, height = 8
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for pixelY in 2..<6 {
            for pixelX in 3..<8 {
                pixels[(pixelY * width + pixelX) * 4 + 3] = 255
            }
        }
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        let image = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))

        let trimmed = await HeroArtwork.trimTransparentEdges(of: image)

        #expect(trimmed.width == 5)
        #expect(trimmed.height == 4)
    }

    @Test func episodeURLsUseSeriesArtworkFromParentFields() throws {
        let client = makeClient()
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.seriesID = "series-1"
        episode.parentBackdropItemID = "series-1"
        episode.parentBackdropImageTags = ["series-backdrop"]
        episode.parentLogoItemID = "series-1"
        episode.parentLogoImageTag = "series-logo"
        episode.imageTags = ["Logo": "episode-logo", "Primary": "episode-still"]
        episode.backdropImageTags = ["episode-backdrop"]
        let urls = HeroArtwork.urls(for: episode, client: client, size: .home)
        let backdrop = try #require(urls.backdrop)
        #expect(backdrop.absoluteString.contains("/Items/series-1/Images/Backdrop"))
        #expect(backdrop.absoluteString.contains("tag=series-backdrop"))
        let logo = try #require(urls.logo)
        #expect(logo.absoluteString.contains("/Items/series-1/Images/Logo"))
        #expect(logo.absoluteString.contains("tag=series-logo"))
    }

    @Test func episodeURLsUseSeriesItemAndStayTheSameAcrossEpisodes() {
        let client = makeClient()
        var series = BaseItemDto(id: "series-1", name: "Series", type: .series)
        series.imageTags = ["Logo": "series-logo", "Primary": "series-primary"]
        series.backdropImageTags = ["series-backdrop"]
        var first = BaseItemDto(id: "episode-1", name: "First", type: .episode)
        first.seriesID = "series-1"
        first.imageTags = ["Logo": "first-logo"]
        var second = BaseItemDto(id: "episode-2", name: "Second", type: .episode)
        second.seriesID = "series-1"
        second.imageTags = ["Logo": "second-logo"]
        let firstURLs = HeroArtwork.urls(for: first, seriesItem: series, client: client, size: .home)
        let secondURLs = HeroArtwork.urls(for: second, seriesItem: series, client: client, size: .home)
        #expect(firstURLs == secondURLs)
        #expect(firstURLs.logo?.absoluteString.contains("tag=series-logo") == true)
        #expect(firstURLs.backdrop?.absoluteString.contains("tag=series-backdrop") == true)
    }

    @Test func episodeWithoutSeriesArtworkHasNoOwnLogoOrBackdrop() {
        let client = makeClient()
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.seriesID = "series-1"
        episode.imageTags = ["Logo": "episode-logo", "Primary": "episode-still"]
        episode.backdropImageTags = ["episode-backdrop"]
        let urls = HeroArtwork.urls(for: episode, client: client, size: .home)
        #expect(urls.backdrop == nil)
        #expect(urls.logo == nil)
    }

    @Test func seasonUsesSeriesLogoNotSeasonLogo() throws {
        let client = makeClient()
        var season = BaseItemDto(id: "season-1", name: "Season", type: .season)
        season.seriesID = "series-1"
        season.imageTags = ["Logo": "season-logo"]
        season.parentLogoItemID = "season-1"
        season.parentLogoImageTag = "season-logo"
        #expect(HeroArtwork.logoURL(for: season, client: client, size: .home) == nil)

        season.parentLogoItemID = "series-1"
        season.parentLogoImageTag = "series-logo"
        let logo = try #require(HeroArtwork.logoURL(for: season, client: client, size: .home))
        #expect(logo.absoluteString.contains("/Items/series-1/Images/Logo"))
    }

    @Test func episodeBackdropFallsBackToSeriesPrimary() throws {
        let client = makeClient()
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.seriesID = "series-1"
        episode.seriesPrimaryImageTag = "series-primary"
        let backdrop = try #require(HeroArtwork.backdropURL(for: episode, client: client, size: .home))
        #expect(backdrop.absoluteString.contains("/Items/series-1/Images/Primary"))
        #expect(backdrop.absoluteString.contains("tag=series-primary"))
    }

    @Test func seriesCacheKeepsLimitAndEvictsOldest() {
        HeroSeriesCache.removeAll()
        defer { HeroSeriesCache.removeAll() }

        for index in 0...HeroSeriesCache.limit {
            let series = BaseItemDto(id: "series-\(index)", name: "Series", type: .series)
            HeroSeriesCache.store(series, for: "key-\(index)")
        }

        #expect(HeroSeriesCache.items.count == HeroSeriesCache.limit)
        #expect(HeroSeriesCache.item(for: "key-0") == nil)
        #expect(HeroSeriesCache.item(for: "key-\(HeroSeriesCache.limit)")?.id == "series-\(HeroSeriesCache.limit)")
    }

    @Test func resolveSeriesReadsMirrorBeforeAPI() async throws {
        HeroSeriesCache.removeAll()
        defer { HeroSeriesCache.removeAll() }
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }
        let series = BaseItemDto(id: "series-1", name: "Series", type: .series)
        _ = await database.enrichItem(series, libraryID: "lib-tv")
        let coordinator = MirrorCoordinator()
        coordinator.database = database
        let queue = HeroMockQueue()
        HeroMockURLProtocol.queue = queue
        defer { HeroMockURLProtocol.queue = nil }
        let client = try makeMockClient()
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.seriesID = "series-1"

        let resolved = await HeroArtwork.resolveSeriesItem(
            for: episode,
            client: client,
            userID: "user-1",
            serverKey: "https://pelagica.test",
            mirror: coordinator
        )

        #expect(resolved?.id == "series-1")
        #expect(queue.requests.isEmpty)
        #expect(HeroSeriesCache.items.count == 1)
    }

    @Test func resolveSeriesWritesAPIFallbackToMirrorAndCache() async throws {
        HeroSeriesCache.removeAll()
        defer { HeroSeriesCache.removeAll() }
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }
        let coordinator = MirrorCoordinator()
        coordinator.database = database
        let queue = HeroMockQueue()
        queue.enqueue(json: #"""
            {"Id":"series-1","Name":"Series","Type":"Series","Taglines":["Tag"],
             "ImageTags":{"Logo":"logo-tag"},"BackdropImageTags":["backdrop-tag"]}
            """#)
        HeroMockURLProtocol.queue = queue
        defer { HeroMockURLProtocol.queue = nil }
        let client = try makeMockClient()
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.seriesID = "series-1"

        let first = await HeroArtwork.resolveSeriesItem(
            for: episode,
            client: client,
            userID: "user-1",
            serverKey: "https://pelagica.test",
            mirror: coordinator
        )
        #expect(first?.id == "series-1")
        #expect(queue.requests.count == 1)
        #expect(HeroSeriesCache.items.count == 1)
        let mirrored = await database.item(id: "series-1")
        #expect(mirrored?.id == "series-1")
        #expect(mirrored?.taglines == ["Tag"])

        let cached = await HeroArtwork.resolveSeriesItem(
            for: episode,
            client: try makeMockClient(),
            userID: "user-1",
            serverKey: "https://pelagica.test",
            mirror: nil
        )
        #expect(cached?.id == "series-1")
        #expect(queue.requests.count == 1)

        HeroSeriesCache.removeAll()
        let fromMirror = await HeroArtwork.resolveSeriesItem(
            for: episode,
            client: try makeMockClient(),
            userID: "user-1",
            serverKey: "https://pelagica.test",
            mirror: coordinator
        )
        #expect(fromMirror?.id == "series-1")
        #expect(queue.requests.count == 1)
    }

    private func makeMockClient() throws -> JellyfinClient {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [HeroMockURLProtocol.self]
        return JellyfinClient(
            configuration: .init(
                url: try #require(URL(string: "https://pelagica.test")),
                accessToken: "token",
                client: "Pelagica tvOS",
                deviceName: "Apple TV",
                deviceID: "test-device",
                version: "1.0"
            ),
            sessionConfiguration: session
        )
    }
}

private final class HeroMockQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [Data] = []
    private var recorded: [URLRequest] = []

    func enqueue(json: String) {
        lock.lock()
        defer { lock.unlock() }
        responses.append(Data(json.utf8))
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func nextResponse(for request: URLRequest) -> (Int, Data) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        guard !responses.isEmpty else { return (404, Data()) }
        return (200, responses.removeFirst())
    }
}

private class HeroMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: HeroMockQueue?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let queue = Self.queue else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (status, data) = queue.nextResponse(for: request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://pelagica.test")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
