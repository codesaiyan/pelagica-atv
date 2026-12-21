import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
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

    private func episode(id: String, seriesID: String, playedAt: Date) -> BaseItemDto {
        BaseItemDto(
            id: id,
            seriesID: seriesID,
            type: .episode,
            userData: UserItemDataDto(key: id, lastPlayedDate: playedAt)
        )
    }
}
