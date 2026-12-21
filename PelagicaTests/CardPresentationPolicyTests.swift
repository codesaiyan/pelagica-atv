import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Card text and hero copy policy")
struct CardPresentationPolicyTests {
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

        let unnamedSeason = BaseItemDto(id: "season", productionYear: 2021, type: .season)
        #expect(CardTextPolicy.posterLabels(for: unnamedSeason).secondary == "2021")
        #expect(
            CardTextPolicy.posterLabels(for: BaseItemDto(id: "season", type: .season)).secondary == nil
        )
    }

    @Test func posterLabelsHandleMissingFieldsAndEpisodeNumbers() {
        let empty = BaseItemDto(type: .movie)
        let emptyLabels = CardTextPolicy.posterLabels(for: empty)
        #expect(emptyLabels.primary == DetailStrings.noTitle)
        #expect(emptyLabels.secondary == nil)
        #expect(emptyLabels.tertiary == nil)
        #expect(emptyLabels.remainingLine == nil)

        let unnamedEpisode = BaseItemDto(id: "episode", type: .episode)
        let unnamedLabels = CardTextPolicy.posterLabels(for: unnamedEpisode)
        #expect(unnamedLabels.primary == DetailStrings.noTitle)
        #expect(unnamedLabels.secondary == nil)
        #expect(unnamedLabels.tertiary == nil)

        let namedEpisode = BaseItemDto(id: "episode", name: "Episode", type: .episode)
        let namedLabels = CardTextPolicy.posterLabels(for: namedEpisode)
        #expect(namedLabels.secondary == "Episode")
        #expect(namedLabels.tertiary == nil)
    }

    @Test func posterLabelsUseRemainingTimeForEpisodesWithoutNumbers() throws {
        let episode = BaseItemDto(
            id: "episode",
            name: "Episode",
            runTimeTicks: 36_000_000_000,
            type: .episode,
            userData: UserItemDataDto(key: "episode", playbackPositionTicks: 18_000_000_000)
        )
        let remaining = try #require(episode.detailRemainingTimeText)
        let labels = CardTextPolicy.posterLabels(for: episode)
        #expect(labels.tertiary == remaining)
        #expect(labels.remainingLine == .tertiary)
    }

    @Test func posterLabelsTreatClipsAndUnknownTypesByTheirType() throws {
        let clip = playingItem(id: "clip", type: .video, name: "Clip")
        let clipRemaining = try #require(clip.detailRemainingTimeText)
        #expect(CardTextPolicy.posterLabels(for: clip).secondary == clipRemaining)

        var silentClip = BaseItemDto(id: "clip", name: "Clip", productionYear: 2020, type: .video)
        silentClip.runTimeTicks = nil
        #expect(CardTextPolicy.posterLabels(for: silentClip).secondary == nil)

        var folder = BaseItemDto(id: "folder", name: "Folder", productionYear: 2020, type: .folder)
        folder.userData = UserItemDataDto(key: "folder", playbackPositionTicks: 0)
        #expect(CardTextPolicy.posterLabels(for: folder).secondary == "2020")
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

    @Test func landscapeLabelsHandleMissingFieldsAndNoProgressEpisodes() {
        let empty = BaseItemDto(type: .movie)
        let emptyLabels = CardTextPolicy.landscapeLabels(for: empty)
        #expect(emptyLabels.primary == DetailStrings.noTitle)
        #expect(emptyLabels.secondary == nil)
        #expect(emptyLabels.tertiary == nil)
        #expect(emptyLabels.remainingLine == nil)

        let episode = BaseItemDto(
            id: "episode",
            indexNumber: 2,
            name: "Episode",
            parentIndexNumber: 1,
            type: .episode
        )
        let labels = CardTextPolicy.landscapeLabels(for: episode)
        #expect(labels.secondary == "Episode")
        #expect(labels.tertiary == DetailStrings.seasonEpisode(1, 2))
        #expect(labels.remainingLine == nil)

        let movie = BaseItemDto(id: "movie", name: "Movie", productionYear: 2020, type: .movie)
        #expect(CardTextPolicy.landscapeLabels(for: movie).secondary == "2020")
        #expect(
            CardTextPolicy.landscapeLabels(for: BaseItemDto(id: "movie", type: .movie)).secondary == nil
        )
    }

    @Test func episodeLeadingBadgeDependsOnOnDeckAndProgress() {
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: false, hasProgress: false) == nil)
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: true, hasProgress: false) == DetailStrings.upNext)
        #expect(CardTextPolicy.episodeLeadingBadge(isOnDeck: true, hasProgress: true) == DetailStrings.inProgress)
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

    @Test func heroTextHandlesEmptyTaglinesAndDistinctDetailItems() {
        var empty = BaseItemDto(id: "movie", type: .movie)
        empty.taglines = []
        #expect(HomeHeroText.taglines(for: empty).isEmpty)
        #expect(HomeHeroText.summary(for: empty) == " ")

        var blank = BaseItemDto(id: "movie", type: .movie)
        blank.taglines = ["", ""]
        #expect(HomeHeroText.taglines(for: blank).isEmpty)
        #expect(HomeHeroText.summary(for: blank) == " ")

        let item = BaseItemDto(
            id: "episode",
            indexNumber: 2,
            name: "Episode",
            parentIndexNumber: 1,
            type: .episode
        )
        let details = BaseItemDto(id: "series", name: "Series", productionYear: 2020, type: .series)
        let facts = HomeHeroText.facts(for: item, detailsItem: details)
        #expect(facts.tokens.first == DetailStrings.seasonEpisode(1, 2))
        #expect(facts.tokens.filter { $0 == DetailStrings.seasonEpisode(1, 2) }.count == 1)
        #expect(facts.tokens.contains("2020"))

        let movie = BaseItemDto(id: "movie", name: "Movie", type: .movie)
        let movieFacts = HomeHeroText.facts(for: movie, detailsItem: movie)
        #expect(movieFacts.tokens.isEmpty)
        #expect(movieFacts.contentRating == nil)
    }
}
