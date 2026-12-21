import Foundation
import Get
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct LibraryItemsPolicyTests {
    @Test func requestParametersForMovieLibrary() {
        let parameters = LibraryItemsPolicy.requestParameters(
            for: .init(
                query: .library(id: "lib-1", collectionType: .movies),
                watchFilter: .unwatched,
                locationTypes: [.fileSystem]
            ),
            startIndex: 48,
            userID: "user-1",
            limit: 48
        )
        #expect(parameters?.parentID == "lib-1")
        #expect(parameters?.userID == "user-1")
        #expect(parameters?.startIndex == 48)
        #expect(parameters?.limit == 48)
        #expect(parameters?.isRecursive == true)
        #expect(parameters?.includeItemTypes == [.movie])
        #expect(parameters?.filters == [.isUnplayed])
        #expect(parameters?.enableTotalRecordCount == false)
        #expect(parameters?.enableImageTypes == [.primary])
        #expect(parameters?.locationTypes == [.fileSystem])

        let missingID = LibraryItemsPolicy.requestParameters(
            for: .init(
                query: .library(id: nil, collectionType: .movies),
                watchFilter: .all,
                locationTypes: nil
            ),
            startIndex: 0,
            userID: nil,
            limit: 48
        )
        #expect(missingID == nil)
    }

    @Test func requestParametersForFavoritesKeepFavoriteFilter() {
        let parameters = LibraryItemsPolicy.requestParameters(
            for: .init(
                query: .favorites(type: .series),
                watchFilter: .watched,
                locationTypes: nil
            ),
            startIndex: 0,
            userID: "user-1",
            limit: 48
        )
        #expect(parameters?.isRecursive == true)
        #expect(parameters?.includeItemTypes == [.series])
        #expect(parameters?.filters == [.isPlayed, .isFavorite])
        #expect(parameters?.parentID == nil)
    }

    @Test func watchFilterModes() {
        #expect(
            LibraryItemsPolicy.watchFilterMode(
                query: .library(id: "lib-1", collectionType: .tvshows),
                watchFilter: .all
            ) == .unchanged
        )
        #expect(
            LibraryItemsPolicy.watchFilterMode(
                query: .library(id: "lib-1", collectionType: .movies),
                watchFilter: .inProgress
            ) == .replaceFilters([.isResumable])
        )
        #expect(
            LibraryItemsPolicy.watchFilterMode(
                query: .library(id: "lib-1", collectionType: .tvshows),
                watchFilter: .inProgress
            ) == .tvSeriesInProgress
        )
        #expect(
            LibraryItemsPolicy.watchFilterMode(
                query: .favorites(type: .movie),
                watchFilter: .inProgress
            ) == .replaceFilters([.isResumable])
        )
    }

    @Test func mirrorQueryMapsSupportedScopesAndCursor() {
        let cursor = LibraryCursor(sortName: "Alien", id: "movie-2")
        let library = LibraryItemsPolicy.mirrorQuery(
            query: .library(id: "lib-1", collectionType: .movies),
            watchFilter: .inProgress,
            locationTypes: [.fileSystem],
            cursor: cursor,
            limit: 48
        )
        #expect(library?.scope == .library(id: "lib-1", collectionType: "movies"))
        #expect(library?.watchFilter == .inProgress)
        #expect(library?.locationTypes == [LocationType.fileSystem.rawValue])
        #expect(library?.cursorSortName == "Alien")
        #expect(library?.cursorID == "movie-2")
        #expect(library?.limit == 48)

        let favorites = LibraryItemsPolicy.mirrorQuery(
            query: .favorites(type: .movie),
            watchFilter: .watched,
            locationTypes: nil,
            cursor: nil,
            limit: 24
        )
        #expect(favorites?.scope == .favorites(type: "Movie"))
        #expect(favorites?.watchFilter == .watched)
        #expect(favorites?.cursorSortName == nil)
        #expect(favorites?.limit == 24)

        let unsupported = LibraryItemsPolicy.mirrorQuery(
            query: .library(id: "lib-1", collectionType: .books),
            watchFilter: .all,
            locationTypes: nil,
            cursor: nil,
            limit: 48
        )
        #expect(unsupported == nil)
    }

    @Test func localPageOutcomeSetsCursorAndCount() {
        let item = BaseItemDto(id: "movie-1", name: "Alien", sortName: "Alien")
        let page = MirrorLibraryPage(items: [item], hasMore: true, totalCount: nil)
        let outcome = LibraryItemsPolicy.localPageOutcome(items: [item], page: page)
        #expect(outcome.lastPageWasFull)
        #expect(outcome.totalCount == nil)
        #expect(outcome.cursor == LibraryCursor(sortName: "Alien", id: "movie-1"))

        let last = MirrorLibraryPage(items: [item], hasMore: false, totalCount: nil)
        #expect(LibraryItemsPolicy.localPageOutcome(items: [item], page: last).totalCount == 1)
        #expect(LibraryItemsPolicy.nextCursor(from: BaseItemDto(name: "No ID")) == nil)
    }

    @Test func serverPageOutcomeUsesServerCountOrLoadedCount() {
        let items = [BaseItemDto(id: "movie-1"), BaseItemDto(id: "movie-2")]
        let full = LibraryItemsPolicy.serverPageOutcome(
            items: items,
            pageCount: 48,
            totalRecordCount: nil,
            batchSize: 48
        )
        #expect(full.lastPageWasFull)
        #expect(full.totalCount == 2)
        #expect(full.cursor == nil)

        let short = LibraryItemsPolicy.serverPageOutcome(
            items: items,
            pageCount: 2,
            totalRecordCount: 10,
            batchSize: 48
        )
        #expect(!short.lastPageWasFull)
        #expect(short.totalCount == 10)
    }

    @Test func loadMoreThresholdChecksStateAndBounds() {
        #expect(LibraryItemsPolicy.shouldLoadMore(
            at: 8, itemCount: 16, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 7, itemCount: 16, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 16, itemCount: 16, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 8, itemCount: 16, hasMore: false, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 8, itemCount: 16, hasMore: true, isLoadingMore: true, threshold: 8
        ))
    }
}
