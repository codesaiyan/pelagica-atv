import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Home hero artwork")
struct HomeHeroArtworkTests {
    @Test("box set without a backdrop uses its primary image")
    func boxSetFallsBackToPrimary() {
        var item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        item.imageTags = ["Primary": "primary-tag"]
        let source = HomeHeroArtwork.backdropSource(for: item)
        #expect(source?.itemID == "boxset-1")
        #expect(source?.type == .primary)
        #expect(source?.tag == "primary-tag")
    }

    @Test("box set with a backdrop keeps the backdrop")
    func boxSetPrefersBackdrop() {
        var item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        item.backdropImageTags = ["backdrop-tag"]
        item.imageTags = ["Primary": "primary-tag"]
        let source = HomeHeroArtwork.backdropSource(for: item)
        #expect(source?.type == .backdrop)
        #expect(source?.tag == "backdrop-tag")
    }

    @Test("non-box-set without a backdrop has no fallback")
    func movieWithoutBackdropHasNoFallback() {
        var item = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        item.imageTags = ["Primary": "primary-tag"]
        #expect(HomeHeroArtwork.backdropSource(for: item) == nil)
    }

    @Test("box set without images has no fallback")
    func boxSetWithoutImagesHasNoFallback() {
        let item = BaseItemDto(id: "boxset-1", name: "Action", type: .boxSet)
        #expect(HomeHeroArtwork.backdropSource(for: item) == nil)
    }
}
