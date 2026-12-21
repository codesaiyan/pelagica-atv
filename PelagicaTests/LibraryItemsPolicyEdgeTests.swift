import Foundation
import Get
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Library items policy edge cases")
struct LibraryItemsPolicyEdgeTests {
    private func request(
        query: LibraryItemsModel.Query,
        watchFilter: LibraryItemsModel.WatchFilter,
        locationTypes: [LocationType]? = nil,
        startIndex: Int = 0,
        userID: String? = nil,
        limit: Int = 24
    ) -> Paths.GetItemsParameters? {
        LibraryItemsPolicy.requestParameters(
            for: .init(query: query, watchFilter: watchFilter, locationTypes: locationTypes),
            startIndex: startIndex,
            userID: userID,
            limit: limit
        )
    }

    @Test func requestParametersForTVShowsAndDefaultScopes() {
        let tvParameters = request(
            query: .library(id: "tv-1", collectionType: .tvshows),
            watchFilter: .all
        )
        #expect(tvParameters?.parentID == "tv-1")
        #expect(tvParameters?.isRecursive == true)
        #expect(tvParameters?.includeItemTypes == [.series])
        #expect(tvParameters?.filters == nil)
        #expect(tvParameters?.enableTotalRecordCount == false)
        #expect(tvParameters?.imageTypeLimit == 1)
        #expect(tvParameters?.enableImageTypes == [.primary])

        let boxSets = request(
            query: .library(id: "box-1", collectionType: .boxsets),
            watchFilter: .unwatched,
            locationTypes: [.fileSystem]
        )
        #expect(boxSets?.parentID == "box-1")
        #expect(boxSets?.isRecursive == false)
        #expect(boxSets?.includeItemTypes == nil)
        #expect(boxSets?.filters == [.isUnplayed])
        #expect(boxSets?.locationTypes == [.fileSystem])
        #expect(boxSets?.startIndex == 0)
        #expect(boxSets?.limit == 24)
        #expect(boxSets?.userID == nil)

        let unsupported = request(
            query: .library(id: "books-1", collectionType: .books),
            watchFilter: .watched
        )
        #expect(unsupported?.isRecursive == false)
        #expect(unsupported?.includeItemTypes == nil)
        #expect(unsupported?.filters == [.isPlayed])
        #expect(request(query: .library(id: nil, collectionType: .movies), watchFilter: .all) == nil)
    }

    @Test func favoritesKeepFavoriteFilterOnEveryWatchFilter() {
        let all = request(query: .favorites(type: .movie), watchFilter: .all)
        #expect(all?.isRecursive == true)
        #expect(all?.includeItemTypes == [.movie])
        #expect(all?.filters == [.isFavorite])
        #expect(all?.parentID == nil)

        let unwatched = request(query: .favorites(type: .movie), watchFilter: .unwatched)
        #expect(unwatched?.filters == [.isUnplayed, .isFavorite])

        let inProgress = request(query: .favorites(type: .movie), watchFilter: .inProgress)
        #expect(inProgress?.filters == [.isUnplayed, .isFavorite])

        let watched = request(query: .favorites(type: .movie), watchFilter: .watched)
        #expect(watched?.filters == [.isPlayed, .isFavorite])
    }

    @Test func watchFilterModeLeavesNonProgressFiltersUnchanged() {
        for watchFilter in [LibraryItemsModel.WatchFilter.all, .unwatched, .watched] {
            #expect(LibraryItemsPolicy.watchFilterMode(
                query: .library(id: "lib-1", collectionType: .tvshows),
                watchFilter: watchFilter
            ) == .unchanged)
            #expect(LibraryItemsPolicy.watchFilterMode(
                query: .library(id: "lib-1", collectionType: .movies),
                watchFilter: watchFilter
            ) == .unchanged)
            #expect(LibraryItemsPolicy.watchFilterMode(
                query: .favorites(type: .movie),
                watchFilter: watchFilter
            ) == .unchanged)
        }
        #expect(LibraryItemsPolicy.watchFilterMode(
            query: .library(id: "lib-1", collectionType: .boxsets),
            watchFilter: .inProgress
        ) == .replaceFilters([.isResumable]))
        #expect(LibraryItemsPolicy.watchFilterMode(
            query: .library(id: nil, collectionType: .movies),
            watchFilter: .inProgress
        ) == .replaceFilters([.isResumable]))
    }

    @Test func mirrorQueryMapsEveryWatchFilterAndRejectsMissingScope() {
        let filters: [(LibraryItemsModel.WatchFilter, MirrorWatchFilter)] = [
            (.all, .all),
            (.unwatched, .unwatched),
            (.inProgress, .inProgress),
            (.watched, .watched)
        ]
        for (input, expected) in filters {
            let query = LibraryItemsPolicy.mirrorQuery(
                query: .library(id: "lib-1", collectionType: .tvshows),
                watchFilter: input,
                locationTypes: nil,
                cursor: nil,
                limit: 12
            )
            #expect(query?.scope == .library(id: "lib-1", collectionType: "tvshows"))
            #expect(query?.watchFilter == expected)
            #expect(query?.limit == 12)
        }
        #expect(LibraryItemsPolicy.mirrorQuery(
            query: .library(id: nil, collectionType: .movies),
            watchFilter: .all, locationTypes: nil, cursor: nil, limit: 12
        ) == nil)
        #expect(LibraryItemsPolicy.mirrorQuery(
            query: .library(id: "lib-1", collectionType: nil),
            watchFilter: .all, locationTypes: nil, cursor: nil, limit: 12
        ) == nil)

        let favorite = LibraryItemsPolicy.mirrorQuery(
            query: .favorites(type: .episode),
            watchFilter: .watched,
            locationTypes: [.fileSystem],
            cursor: LibraryCursor(sortName: "Alien", id: "item-2"),
            limit: 5
        )
        #expect(favorite?.scope == .favorites(type: "Episode"))
        #expect(favorite?.watchFilter == .watched)
        #expect(favorite?.locationTypes == ["FileSystem"])
        #expect(favorite?.cursorSortName == "Alien")
        #expect(favorite?.cursorID == "item-2")
        #expect(favorite?.limit == 5)
    }

    @Test func localPageOutcomeHandlesEmptyPagesAndCursorFallbacks() {
        let empty = MirrorLibraryPage(items: [], hasMore: false, totalCount: nil)
        let emptyOutcome = LibraryItemsPolicy.localPageOutcome(items: [], page: empty)
        #expect(!emptyOutcome.lastPageWasFull)
        #expect(emptyOutcome.totalCount == 0)
        #expect(emptyOutcome.cursor == nil)

        let moreEmpty = MirrorLibraryPage(items: [], hasMore: true, totalCount: 0)
        let moreOutcome = LibraryItemsPolicy.localPageOutcome(items: [], page: moreEmpty)
        #expect(moreOutcome.lastPageWasFull)
        #expect(moreOutcome.totalCount == 0)
        #expect(moreOutcome.cursor == nil)

        #expect(LibraryItemsPolicy.nextCursor(
            from: BaseItemDto(id: "id", name: "Name")
        ) == LibraryCursor(sortName: "Name", id: "id"))
        #expect(LibraryItemsPolicy.nextCursor(
            from: BaseItemDto(id: "id", name: "Name", sortName: "Sort")
        ) == LibraryCursor(sortName: "Sort", id: "id"))
        #expect(LibraryItemsPolicy.nextCursor(
            from: BaseItemDto(id: "id")
        ) == LibraryCursor(sortName: "", id: "id"))
        #expect(LibraryItemsPolicy.nextCursor(from: BaseItemDto(name: "Name")) == nil)
        #expect(LibraryItemsPolicy.nextCursor(from: nil) == nil)
    }

    @Test func serverPageOutcomeHandlesEmptyAndBoundaries() {
        let empty = LibraryItemsPolicy.serverPageOutcome(
            items: [], pageCount: 0, totalRecordCount: nil, batchSize: 48
        )
        #expect(!empty.lastPageWasFull)
        #expect(empty.totalCount == 0)
        #expect(empty.cursor == nil)

        let partial = LibraryItemsPolicy.serverPageOutcome(
            items: [], pageCount: 47, totalRecordCount: 5, batchSize: 48
        )
        #expect(!partial.lastPageWasFull)
        #expect(partial.totalCount == 5)

        let full = LibraryItemsPolicy.serverPageOutcome(
            items: [], pageCount: 48, totalRecordCount: 0, batchSize: 48
        )
        #expect(full.lastPageWasFull)
        #expect(full.totalCount == 0)

        let over = LibraryItemsPolicy.serverPageOutcome(
            items: [BaseItemDto(id: "a")], pageCount: 49, totalRecordCount: nil, batchSize: 48
        )
        #expect(over.lastPageWasFull)
        #expect(over.totalCount == 1)
        #expect(over.cursor == nil)
    }

    @Test func loadMoreThresholdHandlesEmptyAndBounds() {
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 0, itemCount: 0, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: -1, itemCount: 10, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 10, itemCount: 10, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 0, itemCount: 10, hasMore: true, isLoadingMore: false, threshold: 0
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 0, itemCount: 10, hasMore: true, isLoadingMore: false, threshold: -1
        ))
        #expect(LibraryItemsPolicy.shouldLoadMore(
            at: 0, itemCount: 10, hasMore: true, isLoadingMore: false, threshold: 20
        ))
        #expect(LibraryItemsPolicy.shouldLoadMore(
            at: 8, itemCount: 16, hasMore: true, isLoadingMore: false, threshold: 8
        ))
        #expect(!LibraryItemsPolicy.shouldLoadMore(
            at: 7, itemCount: 16, hasMore: true, isLoadingMore: false, threshold: 8
        ))
    }
}
