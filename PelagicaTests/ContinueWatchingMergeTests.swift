import JellyfinAPI
import XCTest
@testable import Pelagica

@MainActor
final class ContinueWatchingMergeTests: XCTestCase {
    func testKeepsOneCardPerSeriesAndUsesNewestEpisode() {
        let old = episode(id: "old", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 10))
        let new = episode(id: "new", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 30))
        let movie = BaseItemDto(
            id: "movie",
            type: .movie,
            userData: UserItemDataDto(key: "movie", lastPlayedDate: Date(timeIntervalSince1970: 20))
        )

        let merged = ContinueWatchingMerge.merge(resume: [old, new, movie], nextUp: [], limit: 10)

        XCTAssertEqual(merged.compactMap(\.id), ["new", "movie"])
    }

    func testNextUpAddsOnlyMissingSeries() {
        let resume = episode(id: "resume", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 30))
        let duplicate = episode(id: "duplicate", seriesID: "series-a", playedAt: Date(timeIntervalSince1970: 50))
        let next = episode(id: "next", seriesID: "series-b", playedAt: Date(timeIntervalSince1970: 40))

        let merged = ContinueWatchingMerge.merge(resume: [resume], nextUp: [duplicate, next], limit: 10)

        XCTAssertEqual(merged.compactMap(\.id), ["next", "resume"])
    }

    func testSortsByRecencyAndAppliesLimit() {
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

        XCTAssertEqual(merged.compactMap(\.id), ["newest", "middle"])
    }

    func testZeroLimitReturnsNothing() {
        let item = BaseItemDto(id: "movie", type: .movie)
        XCTAssertTrue(ContinueWatchingMerge.merge(resume: [item], nextUp: [item], limit: 0).isEmpty)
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
