import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Favorites row slice")
struct FavoritesRowSliceTests {
    @Test func sliceKeepsLimitAndReportsMore() {
        let items = [
            BaseItemDto(id: "a", type: .movie),
            BaseItemDto(id: "b", type: .movie),
            BaseItemDto(id: "c", type: .movie)
        ]
        let result = FavoritesRowSlice.slice(items, limit: 2)
        #expect(result.items.compactMap(\.id) == ["a", "b"])
        #expect(result.hasMore)
    }

    @Test func exactLimitHasNoMore() {
        let items = [
            BaseItemDto(id: "a", type: .movie),
            BaseItemDto(id: "b", type: .movie)
        ]
        let result = FavoritesRowSlice.slice(items, limit: 2)
        #expect(result.items.count == 2)
        #expect(!result.hasMore)
    }

    @Test func emptyAndOversizedInputsAreHandled() {
        let empty = FavoritesRowSlice.slice([], limit: 2)
        #expect(empty.items.isEmpty)
        #expect(!empty.hasMore)

        let items = [
            BaseItemDto(id: "a", type: .movie),
            BaseItemDto(id: "b", type: .movie)
        ]
        let all = FavoritesRowSlice.slice(items, limit: 10)
        #expect(all.items.compactMap(\.id) == ["a", "b"])
        #expect(!all.hasMore)

        let single = FavoritesRowSlice.slice(items, limit: 1)
        #expect(single.items.compactMap(\.id) == ["a"])
        #expect(single.hasMore)
    }

    @Test func nonPositiveLimitReturnsEmpty() {
        let items = [BaseItemDto(id: "a", type: .movie)]
        let zero = FavoritesRowSlice.slice(items, limit: 0)
        let negative = FavoritesRowSlice.slice(items, limit: -1)
        #expect(zero.items.isEmpty)
        #expect(!zero.hasMore)
        #expect(negative.items.isEmpty)
        #expect(!negative.hasMore)
    }
}
