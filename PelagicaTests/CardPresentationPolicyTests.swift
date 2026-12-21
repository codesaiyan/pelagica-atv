import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Card and detail presentation policy")
struct CardPresentationPolicyTests {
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

    private func playingItem(
        id: String,
        type: BaseItemKind,
        name: String? = "Episode",
        runtimeSeconds: Int = 3600,
        positionSeconds: Int = 1800
    ) -> BaseItemDto {
        let ticks = runtimeSeconds * 10_000_000
        let position = positionSeconds * 10_000_000
        return BaseItemDto(
            id: id,
            indexNumber: type == .episode ? 2 : nil,
            name: name,
            parentIndexNumber: type == .episode ? 1 : nil,
            productionYear: 2020,
            runTimeTicks: ticks,
            seriesName: type == .episode ? "Show" : nil,
            type: type,
            userData: UserItemDataDto(key: id, playbackPositionTicks: position)
        )
    }

    @Test func posterLabelsKeepEpisodeRemainingTimeOnTertiaryLine() throws {
        let episode = playingItem(id: "ep", type: .episode)
        let labels = CardTextPolicy.posterLabels(for: episode)
        let remaining = try #require(episode.detailRemainingTimeText)
        #expect(labels.primary == "Show")
        #expect(labels.secondary == "Episode")
        #expect(labels.tertiary == "\(DetailStrings.seasonEpisode(1, 2)) · \(remaining)")
        #expect(labels.remainingLine == .tertiary)
    }

    @Test func posterLabelsKeepMovieRemainingTimeOnSecondaryLine() throws {
        let movie = playingItem(id: "movie", type: .movie, name: "Movie")
        let labels = CardTextPolicy.posterLabels(for: movie)
        let remaining = try #require(movie.detailRemainingTimeText)
        #expect(labels.primary == "Movie")
        #expect(labels.secondary == remaining)
        #expect(labels.tertiary == nil)
        #expect(labels.remainingLine == .secondary)
    }

    @Test func posterLabelsUseYearAndSeasonNameWithoutProgress() {
        let movie = BaseItemDto(id: "movie", name: "Movie", productionYear: 2020, type: .movie)
        let movieLabels = CardTextPolicy.posterLabels(for: movie)
        #expect(movieLabels.secondary == "2020")
        #expect(movieLabels.remainingLine == nil)

        let season = BaseItemDto(id: "season", name: "Season One", type: .season)
        let seasonLabels = CardTextPolicy.posterLabels(for: season)
        #expect(seasonLabels.secondary == "Season One")
        #expect(seasonLabels.tertiary == nil)
    }

    @Test func landscapeLabelsUseEpisodeNameAndRemainingTime() throws {
        let episode = playingItem(id: "ep", type: .episode)
        let labels = CardTextPolicy.landscapeLabels(for: episode)
        let remaining = try #require(episode.detailRemainingTimeText)
        #expect(labels.secondary == "Episode")
        #expect(labels.tertiary == "\(DetailStrings.seasonEpisode(1, 2)) · \(remaining)")
        #expect(labels.remainingLine == .tertiary)

        let movie = playingItem(id: "movie", type: .movie, name: "Movie")
        let movieLabels = CardTextPolicy.landscapeLabels(for: movie)
        #expect(movieLabels.secondary == remaining)
        #expect(movieLabels.remainingLine == .secondary)
    }

    @Test func episodeLeadingBadgeDependsOnOnDeckAndProgress() {
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: false, hasProgress: false) == nil)
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: true, hasProgress: false) == DetailStrings.upNext)
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: true, hasProgress: true) == DetailStrings.inProgress)
    }

    @Test func ratingPolicyFormatsValuesAndFreshThreshold() {
        #expect(DetailRatingPolicy.hasRatings(community: nil, critics: nil) == false)
        #expect(DetailRatingPolicy.hasRatings(community: 8, critics: nil))
        #expect(DetailRatingPolicy.hasRatings(community: nil, critics: 80))
        #expect(DetailRatingPolicy.criticsValue(84.4) == "84%")
        #expect(DetailRatingPolicy.isFreshCritics(59.9) == false)
        #expect(DetailRatingPolicy.isFreshCritics(60))
        #expect(DetailRatingPolicy.communityAccessibilityLabel(8).contains(DetailStrings.communityRating))
        #expect(DetailRatingPolicy.criticsAccessibilityLabel(84).contains(DetailStrings.criticsRating))
    }

    @Test func heroTextFiltersTaglinesAndKeepsEpisodeFactOnce() {
        let episode = BaseItemDto(
            id: "ep",
            indexNumber: 2,
            name: "Episode",
            parentIndexNumber: 1,
            taglines: ["First", "", "Second"],
            type: .episode
        )
        #expect(HomeHeroText.taglines(for: episode) == ["First", "Second"])
        #expect(HomeHeroText.summary(for: episode) == "First\nSecond")
        let facts = HomeHeroText.facts(for: episode, detailsItem: episode)
        #expect(facts.tokens.first == DetailStrings.seasonEpisode(1, 2))
        #expect(facts.tokens.filter { $0 == DetailStrings.seasonEpisode(1, 2) }.count == 1)

        let empty = BaseItemDto(id: "movie", type: .movie)
        #expect(HomeHeroText.summary(for: empty) == " ")
    }

    @Test func cardArtworkPolicyBuildsPosterAndLandscapeURLs() throws {
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        movie.imageTags = ["Primary": "primary-tag"]
        movie.backdropImageTags = ["backdrop-tag"]
        let client = makeClient()

        let poster = try #require(CardArtworkPolicy.posterURL(
            for: movie,
            client: client,
            width: 100,
            displayScale: 2
        ))
        let posterText = poster.absoluteString
        #expect(posterText.contains("/Items/movie-1/Images/Primary"))
        #expect(posterText.contains("tag=primary-tag"))
        #expect(posterText.contains("maxWidth=240"))
        #expect(posterText.contains("maxHeight=320"))

        let landscape = try #require(CardArtworkPolicy.landscapeURL(
            for: movie,
            client: client,
            width: 320,
            displayScale: 2
        ))
        let landscapeText = landscape.absoluteString
        #expect(landscapeText.contains("/Items/movie-1/Images/Backdrop"))
        #expect(landscapeText.contains("fillWidth=640"))
        #expect(CardArtworkPolicy.posterURL(for: movie, client: nil, width: 100, displayScale: 2) == nil)
        #expect(CardArtworkPolicy.landscapeURL(for: movie, client: nil, width: 320, displayScale: 2) == nil)
    }

    @Test func personAndProfileArtworkUsePrimaryImageTag() throws {
        let client = makeClient()
        let person = BaseItemDto(id: "person-1", imageTags: ["Primary": "person-tag"])
        let personURL = try #require(PersonDetailArtwork.portraitURL(
            for: person,
            personID: "person-1",
            client: client,
            width: 352,
            height: 352
        ))
        #expect(personURL.absoluteString.contains("/Items/person-1/Images/Primary"))
        #expect(personURL.absoluteString.contains("tag=person-tag"))

        let user = UserDto(id: "user-1", name: "User", primaryImageTag: "user-tag")
        let userURL = try #require(ProfileArtwork.userImageURL(user: user, client: client))
        #expect(userURL.absoluteString.contains("/UserImage"))
        #expect(userURL.absoluteString.contains("userId=user-1"))
        #expect(userURL.absoluteString.contains("tag=user-tag"))
        #expect(ProfileArtwork.userImageURL(user: UserDto(id: "user-2", name: "No Image"), client: client) == nil)
    }
}
