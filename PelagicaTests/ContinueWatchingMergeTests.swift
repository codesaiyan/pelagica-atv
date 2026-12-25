import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct ContinueWatchingMergeTests {
    @Test func testKeepsOneCardPerSeriesAndUsesNewestEpisode() {
        let old = episode(id: "old", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 10))
        let new = episode(id: "new", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 30))
        let movie = BaseItemDto(
            id: "movie",
            type: .movie,
            userData: UserItemDataDto(key: "movie", lastPlayedDate: Date(timeIntervalSince1970: 20))
        )

        let merged = ContinueWatchingMerge.merge(resume: [old, new, movie], nextUp: [], limit: 10)

        #expect(merged.compactMap(\.id) == ["new", "movie"])
    }

    @Test func testNextUpAddsOnlyMissingSeries() {
        let resume = episode(id: "resume", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 30))
        let duplicate = episode(id: "duplicate", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 50))
        let next = episode(id: "next", seriesID: "series-b", playedAt: Date(timeIntervalSince1970: 40))

        let merged = ContinueWatchingMerge.merge(resume: [resume], nextUp: [duplicate, next], limit: 10)

        #expect(merged.compactMap(\.id) == ["next", "resume"])
    }

    @Test func testLatestEpisodeWinsOverNewerRewatchOfEarlierEpisode() {
        let latest = episode(
            id: "s2e11", seriesID: "series-a", season: 2, episode: 11,
            playedAt: Date(timeIntervalSince1970: 10)
        )
        let rewatch = episode(
            id: "s2e9", seriesID: "series-a", season: 2, episode: 9,
            playedAt: Date(timeIntervalSince1970: 30)
        )

        let merged = ContinueWatchingMerge.merge(resume: [rewatch, latest], nextUp: [], limit: 10)

        #expect(merged.compactMap(\.id) == ["s2e11"])
    }

    @Test func testLatestEpisodeWinsAcrossSeasons() {
        let earlier = episode(
            id: "s2e11", seriesID: "series-a", season: 2, episode: 11,
            playedAt: Date(timeIntervalSince1970: 30)
        )
        let later = episode(
            id: "s3e1", seriesID: "series-a", season: 3, episode: 1,
            playedAt: Date(timeIntervalSince1970: 10)
        )

        let merged = ContinueWatchingMerge.merge(resume: [earlier, later], nextUp: [], limit: 10)

        #expect(merged.compactMap(\.id) == ["s3e1"])
    }

    @Test func testNextUpLaterEpisodeWinsOverResumedEarlierEpisode() {
        let rewatch = episode(
            id: "s2e9", seriesID: "series-a", season: 2, episode: 9,
            playedAt: Date(timeIntervalSince1970: 30)
        )
        let next = episode(
            id: "s2e11", seriesID: "series-a", season: 2, episode: 11,
            playedAt: Date(timeIntervalSince1970: 10)
        )

        let merged = ContinueWatchingMerge.merge(resume: [rewatch], nextUp: [next], limit: 10)

        #expect(merged.compactMap(\.id) == ["s2e11"])
    }

    @Test func testSameEpisodePrefersResumeOverNextUp() {
        let progress = episode(
            id: "progress", seriesID: "series-a", season: 2, episode: 11,
            playedAt: Date(timeIntervalSince1970: 10)
        )
        let next = episode(
            id: "next", seriesID: "series-a", season: 2, episode: 11,
            playedAt: Date(timeIntervalSince1970: 30)
        )

        let merged = ContinueWatchingMerge.merge(resume: [progress], nextUp: [next], limit: 10)

        #expect(merged.compactMap(\.id) == ["progress"])
    }

    @Test func testSortsByRecencyAndAppliesLimit() {
        let items = [
            BaseItemDto(
                id: "old",
                userData: UserItemDataDto(key: "old", lastPlayedDate: Date(timeIntervalSince1970: 1))
            ),
            BaseItemDto(
                id: "newest",
                userData: UserItemDataDto(key: "newest", lastPlayedDate: Date(timeIntervalSince1970: 3))
            ),
            BaseItemDto(
                id: "middle",
                userData: UserItemDataDto(key: "middle", lastPlayedDate: Date(timeIntervalSince1970: 2))
            )
        ]

        let merged = ContinueWatchingMerge.merge(resume: items, nextUp: [], limit: 2)

        #expect(merged.compactMap(\.id) == ["newest", "middle"])
    }

    @Test func testZeroLimitReturnsNothing() {
        let item = BaseItemDto(id: "movie", type: .movie)
        #expect(ContinueWatchingMerge.merge(resume: [item], nextUp: [item], limit: 0).isEmpty)
    }

    @Test func testEqualRecencyKeepsFirstResumeItem() {
        let first = episode(id: "first", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 20))
        let second = episode(id: "second", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 20))

        let merged = ContinueWatchingMerge.merge(resume: [first, second], nextUp: [], limit: 10)

        #expect(merged.compactMap(\.id) == ["first"])
    }

    @Test func testSkipsItemsWithoutSeriesOrItemID() {
        let missingID = BaseItemDto(type: .movie)
        let seriesWithoutEpisodeID = BaseItemDto(seriesID: "series-a", type: .episode)

        let merged = ContinueWatchingMerge.merge(
            resume: [missingID, seriesWithoutEpisodeID],
            nextUp: [missingID],
            limit: 10
        )

        #expect(merged.count == 1)
        #expect(merged.first?.seriesID == "series-a")
    }

    @Test func testNextUpKeepsFirstItemPerSeries() {
        let first = episode(id: "first", seriesID: "series-b", playedAt: Date(timeIntervalSince1970: 20))
        let second = episode(id: "second", seriesID: "series-b", playedAt: Date(timeIntervalSince1970: 30))

        let merged = ContinueWatchingMerge.merge(resume: [], nextUp: [first, second], limit: 10)

        #expect(merged.compactMap(\.id) == ["first"])
    }

    @Test func testUsesDateCreatedWhenLastPlayedDateIsMissing() {
        var older = BaseItemDto(id: "older", type: .movie)
        older.dateCreated = Date(timeIntervalSince1970: 10)
        var newer = BaseItemDto(id: "newer", type: .movie)
        newer.dateCreated = Date(timeIntervalSince1970: 20)

        let merged = ContinueWatchingMerge.merge(resume: [older, newer], nextUp: [], limit: 10)

        #expect(merged.compactMap(\.id) == ["newer", "older"])
    }

    @Test func testEmptyAndNonPositiveLimitInputsReturnNothing() {
        #expect(ContinueWatchingMerge.merge(resume: [], nextUp: [], limit: 10).isEmpty)
        let item = BaseItemDto(id: "movie", type: .movie)
        #expect(ContinueWatchingMerge.merge(resume: [item], nextUp: [item], limit: -1).isEmpty)
        #expect(ContinueWatchingMerge.merge(resume: [], nextUp: [], limit: 0).isEmpty)
    }

    @Test func testLimitLargerThanCandidatesKeepsAllSorted() {
        let older = BaseItemDto(
            id: "older",
            type: .movie,
            userData: UserItemDataDto(key: "older", lastPlayedDate: Date(timeIntervalSince1970: 1))
        )
        let newer = BaseItemDto(
            id: "newer",
            type: .movie,
            userData: UserItemDataDto(key: "newer", lastPlayedDate: Date(timeIntervalSince1970: 2))
        )
        let merged = ContinueWatchingMerge.merge(resume: [older, newer], nextUp: [], limit: 100)
        #expect(merged.compactMap(\.id) == ["newer", "older"])
    }

    @Test func testDuplicateMovieKeepsNewestResumeItem() {
        let older = BaseItemDto(
            id: "movie",
            type: .movie,
            userData: UserItemDataDto(key: "movie", lastPlayedDate: Date(timeIntervalSince1970: 10))
        )
        let newer = BaseItemDto(
            id: "movie",
            type: .movie,
            userData: UserItemDataDto(key: "movie", lastPlayedDate: Date(timeIntervalSince1970: 20))
        )
        let merged = ContinueWatchingMerge.merge(resume: [older, newer], nextUp: [], limit: 10)
        #expect(merged.count == 1)
        #expect(merged.first?.userData?.lastPlayedDate == Date(timeIntervalSince1970: 20))
    }

    @Test func testEmptySeriesIDFallsBackToItemIDKey() {
        let older = episode(id: "movie", seriesID: "", playedAt: Date(timeIntervalSince1970: 10))
        let newer = episode(id: "movie", seriesID: "", playedAt: Date(timeIntervalSince1970: 20))
        let next = episode(id: "movie", seriesID: "", playedAt: Date(timeIntervalSince1970: 30))
        let merged = ContinueWatchingMerge.merge(resume: [older, newer], nextUp: [next], limit: 10)
        #expect(merged.count == 1)
        #expect(merged.first?.userData?.lastPlayedDate == Date(timeIntervalSince1970: 20))
    }

    @Test func testMissingDatesSortAfterDatedItems() {
        let undated = BaseItemDto(id: "undated", type: .movie)
        let dated = BaseItemDto(
            id: "dated",
            type: .movie,
            userData: UserItemDataDto(key: "dated", lastPlayedDate: Date(timeIntervalSince1970: 1))
        )
        let merged = ContinueWatchingMerge.merge(resume: [undated, dated], nextUp: [], limit: 10)
        #expect(merged.compactMap(\.id) == ["dated", "undated"])
    }

    private func episode(
        id: String,
        seriesID: String,
        season: Int? = nil,
        episode: Int? = nil,
        playedAt: Date
    ) -> BaseItemDto {
        BaseItemDto(
            id: id,
            indexNumber: episode,
            parentIndexNumber: season,
            seriesID: seriesID,
            type: .episode,
            userData: UserItemDataDto(key: id, lastPlayedDate: playedAt)
        )
    }
}
