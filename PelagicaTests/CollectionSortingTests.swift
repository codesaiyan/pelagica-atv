import JellyfinAPI
import XCTest
@testable import Pelagica

@MainActor
final class CollectionSortingTests: XCTestCase {
    func testAscendingSortsByDateWithMissingDatesLast() {
        let items = [
            BaseItemDto(id: "new", productionYear: 2020),
            BaseItemDto(id: "missing"),
            BaseItemDto(id: "old", productionYear: 2010)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateAsc)
        XCTAssertEqual(sorted.compactMap(\.id), ["old", "new", "missing"])
    }

    func testDescendingSortsByDateWithMissingDatesLast() {
        let items = [
            BaseItemDto(id: "old", productionYear: 2010),
            BaseItemDto(id: "missing"),
            BaseItemDto(id: "new", productionYear: 2020)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateDesc)
        XCTAssertEqual(sorted.compactMap(\.id), ["new", "old", "missing"])
    }

    func testPremiereDateWinsOverProductionYear() {
        let premiere = Date(timeIntervalSince1970: 0)
        let items = [
            BaseItemDto(id: "year-only", productionYear: 2030),
            BaseItemDto(id: "dated", premiereDate: premiere)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateAsc)
        XCTAssertEqual(sorted.compactMap(\.id), ["dated", "year-only"])
    }

    func testRandomKeepsEveryItem() {
        let items = [
            BaseItemDto(id: "a"),
            BaseItemDto(id: "b"),
            BaseItemDto(id: "c")
        ]
        let sorted = CollectionSorting.sort(items, by: .random)
        XCTAssertEqual(Set(sorted.compactMap(\.id)), ["a", "b", "c"])
        XCTAssertEqual(sorted.count, items.count)
    }
}
