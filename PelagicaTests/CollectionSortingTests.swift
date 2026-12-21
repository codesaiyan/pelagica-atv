import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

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

    @Test func testAscendingSortsByProductionYear() {
        let items = [
            BaseItemDto(id: "new", productionYear: 2020),
            BaseItemDto(id: "old", productionYear: 2010),
            BaseItemDto(id: "middle", productionYear: 2015)
        ]
        #expect(CollectionSorting.sort(items, by: .premiereDateAsc).compactMap(\.id) == ["old", "middle", "new"])
        #expect(CollectionSorting.sort(items, by: .premiereDateDesc).compactMap(\.id) == ["new", "middle", "old"])
    }

    @Test func testEmptyAndSingleInputsStayIntact() {
        #expect(CollectionSorting.sort([], by: .premiereDateAsc).isEmpty)
        #expect(CollectionSorting.sort([], by: .premiereDateDesc).isEmpty)
        #expect(CollectionSorting.sort([], by: .random).isEmpty)
        let single = [BaseItemDto(id: "only")]
        #expect(CollectionSorting.sort(single, by: .premiereDateAsc).compactMap(\.id) == ["only"])
        #expect(CollectionSorting.sort(single, by: .random).compactMap(\.id) == ["only"])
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

    @Test func testSortingKeepsDuplicateItems() {
        let items = [
            BaseItemDto(id: "same", productionYear: 2020),
            BaseItemDto(id: "same", productionYear: 2020),
            BaseItemDto(id: "older", productionYear: 2010)
        ]
        let sorted = CollectionSorting.sort(items, by: .premiereDateAsc)
        #expect(sorted.count == 3)
        #expect(sorted.first?.id == "older")
    }
}
