import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Home hero artwork")
struct HomeHeroArtworkTests {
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

    @Test("box set without a backdrop uses its primary image")
    func boxSetFallsBackToPrimary() {
        var item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        item.imageTags = ["Primary": "primary-tag"]
        let source = HomeHeroArtwork.backdropSource(for: item)
        #expect(source?.itemID == "boxset-1")
        #expect(source?.type == .primary)
        #expect(source?.tag == "primary-tag")
    }

    @Test("box set with a backdrop keeps the backdrop")
    func boxSetPrefersBackdrop() {
        var item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        item.backdropImageTags = ["backdrop-tag"]
        item.imageTags = ["Primary": "primary-tag"]
        let source = HomeHeroArtwork.backdropSource(for: item)
        #expect(source?.type == .backdrop)
        #expect(source?.tag == "backdrop-tag")
    }

    @Test("non-box-set without a backdrop has no fallback")
    func movieWithoutBackdropHasNoFallback() {
        var item = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        item.imageTags = ["Primary": "primary-tag"]
        #expect(HomeHeroArtwork.backdropSource(for: item) == nil)
    }

    @Test("box set without images has no fallback")
    func boxSetWithoutImagesHasNoFallback() {
        let item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        #expect(HomeHeroArtwork.backdropSource(for: item) == nil)
    }

    @Test func backdropURLNeedsItemAndClientAndBuildsBoxSetFallback() throws {
        var boxSet = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        boxSet.imageTags = ["Primary": "primary-tag"]
        let client = makeClient()
        #expect(HomeHeroArtwork.backdropURL(for: nil, client: client) == nil)
        #expect(HomeHeroArtwork.backdropURL(for: boxSet, client: nil) == nil)
        let url = try #require(HomeHeroArtwork.backdropURL(for: boxSet, client: client))
        #expect(url.absoluteString.contains("/Items/boxset-1/Images/Primary"))
        #expect(url.absoluteString.contains("tag=primary-tag"))
        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        #expect(HomeHeroArtwork.backdropURL(for: movie, client: client) == nil)
    }

    @Test func logoURLPrefersItemLogoThenSeriesThenParent() throws {
        let client = makeClient()
        var series = BaseItemDto(id: "series-1", name: "Series", type: .series)
        series.imageTags = ["Logo": "series-logo"]
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.imageTags = ["Logo": "episode-logo"]
        episode.parentLogoItemID = "parent-1"
        episode.parentLogoImageTag = "parent-logo"

        let seriesLogo = try #require(HomeHeroArtwork.logoURL(for: series, client: client))
        #expect(seriesLogo.absoluteString.contains("/Items/series-1/Images/Logo"))
        #expect(seriesLogo.absoluteString.contains("tag=series-logo"))

        let episodeLogo = try #require(HomeHeroArtwork.logoURL(
            for: episode,
            client: client,
            seriesItem: series
        ))
        #expect(episodeLogo.absoluteString.contains("tag=series-logo"))

        var episodeOnly = BaseItemDto(id: "episode-2", name: "Episode", type: .episode)
        episodeOnly.imageTags = ["Logo": "episode-logo"]
        let ownLogo = try #require(HomeHeroArtwork.logoURL(for: episodeOnly, client: client))
        #expect(ownLogo.absoluteString.contains("tag=episode-logo"))

        var parentOnly = BaseItemDto(id: "episode-3", name: "Episode", type: .episode)
        parentOnly.parentLogoItemID = "parent-1"
        parentOnly.parentLogoImageTag = "parent-logo"
        let parentLogo = try #require(HomeHeroArtwork.logoURL(for: parentOnly, client: client))
        #expect(parentLogo.absoluteString.contains("/Items/parent-1/Images/Logo"))
        #expect(parentLogo.absoluteString.contains("tag=parent-logo"))

        #expect(HomeHeroArtwork.logoURL(for: series, client: nil) == nil)
        #expect(HomeHeroArtwork.logoURL(for: BaseItemDto(id: "movie", type: .movie), client: client) == nil)
    }

    @Test func prefetchRequestsSkipMissingItemsAndClients() {
        let client = makeClient()
        #expect(HomeHeroArtwork.prefetchRequests(for: [], client: client).isEmpty)
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        #expect(HomeHeroArtwork.prefetchRequests(for: [movie], client: client).isEmpty)
        #expect(HomeHeroArtwork.prefetchRequests(for: [movie], client: nil).isEmpty)

        movie.imageTags = ["Logo": "logo-tag"]
        movie.backdropImageTags = ["backdrop-tag"]
        #expect(HomeHeroArtwork.prefetchRequests(for: [movie], client: client).count == 2)
        #expect(HomeHeroArtwork.prefetchRequests(for: [movie], client: nil).isEmpty)
    }
}
