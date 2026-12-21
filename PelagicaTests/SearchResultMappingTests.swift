import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Search result mapping")
struct SearchResultMappingTests {
    @Test func normalizesQueryWhitespace() {
        #expect(SearchResultMapping.normalizedQuery("  Matrix \n") == "Matrix")
        #expect(SearchResultMapping.normalizedQuery("   ") == "")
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
    }

    @Test func emptyHintsMapToEmptyCards() {
        #expect(SearchResultMapping.cardItems(from: []).isEmpty)
    }
}
