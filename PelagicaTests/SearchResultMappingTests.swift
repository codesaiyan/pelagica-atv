import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Search result mapping")
struct SearchResultMappingTests {
    @Test func normalizesQueryWhitespace() {
        #expect(SearchResultMapping.normalizedQuery("  Matrix \n") == "Matrix")
        #expect(SearchResultMapping.normalizedQuery("   ") == "")
        #expect(SearchResultMapping.normalizedQuery("\tMatrix  Reloaded\n") == "Matrix  Reloaded")
        #expect(SearchResultMapping.normalizedQuery("") == "")
    }

    @Test func mapsHintFieldsToCardItem() {
        let item = SearchResultMapping.cardItem(
            id: "movie-1",
            imageTag: "primary-tag",
            name: "Movie",
            productionYear: 2020,
            type: .movie
        )
        #expect(item.id == "movie-1")
        #expect(item.name == "Movie")
        #expect(item.productionYear == 2020)
        #expect(item.type == .movie)
        #expect(item.imageTags?["Primary"] == "primary-tag")
    }

    @Test func missingImageTagLeavesImageTagsNil() {
        let item = SearchResultMapping.cardItem(
            id: "movie-1",
            imageTag: nil,
            name: "Movie",
            productionYear: nil,
            type: .movie
        )
        #expect(item.imageTags == nil)
        #expect(item.productionYear == nil)
    }

    @Test func missingFieldsMapToEmptyCardItem() {
        let item = SearchResultMapping.cardItem(
            id: nil,
            imageTag: nil,
            name: nil,
            productionYear: nil,
            type: nil
        )
        #expect(item.id == nil)
        #expect(item.name == nil)
        #expect(item.type == nil)
        #expect(item.imageTags == nil)

        let tagged = SearchResultMapping.cardItem(
            id: nil,
            imageTag: "tag",
            name: nil,
            productionYear: nil,
            type: nil
        )
        #expect(tagged.id == nil)
        #expect(tagged.imageTags?["Primary"] == "tag")
    }

    @Test func emptyHintsMapToEmptyCards() {
        #expect(SearchResultMapping.cardItems(from: []).isEmpty)
    }

    @Test func cardItemsPreserveHintOrderAndDuplicates() {
        let first = SearchHint(id: "first", name: "First")
        let second = SearchHint(id: "second", itemID: "hint-item", name: "Second")
        let cards = SearchResultMapping.cardItems(from: [first, second, first])
        #expect(cards.count == 3)
        #expect(cards[0].id == "first")
        #expect(cards[1].id == "hint-item")
        #expect(cards[2].id == "first")
    }

    @Test func hintMappingPrefersItemIDAndMapsFields() {
        let preferred = SearchResultMapping.cardItem(for: SearchHint(
            id: "fallback",
            itemID: "item-id",
            name: "Movie",
            primaryImageTag: "tag",
            productionYear: 2020,
            type: .movie
        ))
        #expect(preferred.id == "item-id")
        #expect(preferred.name == "Movie")
        #expect(preferred.imageTags?["Primary"] == "tag")
        #expect(preferred.productionYear == 2020)
        #expect(preferred.type == .movie)

        let fallback = SearchResultMapping.cardItem(for: SearchHint(id: "fallback", name: "Hint"))
        #expect(fallback.id == "fallback")
        #expect(fallback.imageTags == nil)
        #expect(fallback.productionYear == nil)
        #expect(fallback.type == nil)

        let empty = SearchResultMapping.cardItem(for: SearchHint())
        #expect(empty.id == nil)
        #expect(empty.name == nil)
    }
}
