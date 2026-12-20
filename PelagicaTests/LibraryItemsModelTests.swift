import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct LibraryItemsModelTests {
    @Test func testWatchFilterMapsToServerFilters() {
        #expect(LibraryItemsModel.WatchFilter.all.itemFilter == nil)
        #expect(LibraryItemsModel.WatchFilter.unwatched.itemFilter == .isUnplayed)
        #expect(LibraryItemsModel.WatchFilter.inProgress.itemFilter == .isUnplayed)
        #expect(LibraryItemsModel.WatchFilter.watched.itemFilter == .isPlayed)
        #expect(LibraryItemsModel.WatchFilter.all.rawValue == "all")
        #expect(LibraryItemsModel.WatchFilter.inProgress.rawValue == "inProgress")
    }

    @Test func testQueryKeyFollowsWatchFilter() {
        let model = LibraryItemsModel(query: .library(id: "lib-1", collectionType: .movies))
        #expect(model.queryKey == "all")
        model.watchFilter = .unwatched
        #expect(model.queryKey == "unwatched")
        model.watchFilter = .inProgress
        #expect(model.queryKey == "inProgress")
        model.watchFilter = .watched
        #expect(model.queryKey == "watched")
    }

    @Test func testReloadWithoutClientClearsState() async {
        let model = LibraryItemsModel(query: .favorites(type: .movie))
        #expect(model.hasMore)
        #expect(model.displayScale == 1)
        #expect(model.prefetchThreshold == 8)
        await model.reload()
        #expect(model.items.isEmpty)
        #expect(!model.isLoadingMore)
        #expect(model.errorMessage == nil)
        model.loadMoreIfNeeded(at: 0)
        #expect(!model.isLoadingMore)
    }

    @Test func testReloadWithUnsyncedMirrorStaysEmpty() async {
        let state = AppState()
        let model = LibraryItemsModel(query: .library(id: "lib-1", collectionType: .movies))
        model.bind(appState: state)
        await model.reload(force: true)
        #expect(model.items.isEmpty)
        #expect(!model.isLoadingMore)
        #expect(model.errorMessage == nil)
    }
}
