import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct CollectionSortingTests {
    @Test func testAscendingSortsByDateWithMissingDatesLast() {
        let items = [
            BaseItemDto(id: "new", productionYear: 2020),
            BaseItemDto(id: "missing"),
            BaseItemDto(id: "old", productionYear: 2010)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateAsc)
        #expect(sorted.compactMap(\.id) == ["old", "new", "missing"])
    }

    @Test func testDescendingSortsByDateWithMissingDatesLast() {
        let items = [
            BaseItemDto(id: "old", productionYear: 2010),
            BaseItemDto(id: "missing"),
            BaseItemDto(id: "new", productionYear: 2020)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateDesc)
        #expect(sorted.compactMap(\.id) == ["new", "old", "missing"])
    }

    @Test func testPremiereDateWinsOverProductionYear() {
        let premiere = Date(timeIntervalSince1970: 0)
        let items = [
            BaseItemDto(id: "year-only", productionYear: 2030),
            BaseItemDto(id: "dated", premiereDate: premiere)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateAsc)
        #expect(sorted.compactMap(\.id) == ["dated", "year-only"])
    }

    @Test func testRandomKeepsEveryItem() {
        let items = [
            BaseItemDto(id: "a"),
            BaseItemDto(id: "b"),
            BaseItemDto(id: "c")
        ]
        let sorted = CollectionSorting.sort(items, by: .random)
        #expect(Set(sorted.compactMap(\.id)) == ["a", "b", "c"])
        #expect(sorted.count == items.count)
    }
}
