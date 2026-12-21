//
//  LibraryItemsPolicy.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

nonisolated struct LibraryCursor: Equatable, Sendable {
    let sortName: String
    let id: String
}

nonisolated struct LibraryPageOutcome: Equatable, Sendable {
    let lastPageWasFull: Bool
    let totalCount: Int?
    let cursor: LibraryCursor?
}

/// Pure request, mirror and page rules for the library grid.
nonisolated enum LibraryItemsPolicy {
    nonisolated enum WatchFilterMode: Equatable {
        case unchanged
        case replaceFilters([ItemFilter])
        case tvSeriesInProgress
    }

    nonisolated struct RequestInput {
        let query: LibraryItemsModel.Query
        let watchFilter: LibraryItemsModel.WatchFilter
        let locationTypes: [LocationType]?
    }

    static func requestParameters(
        for input: RequestInput,
        startIndex: Int,
        userID: String?,
        limit: Int
    ) -> Paths.GetItemsParameters? {
        var parameters = Paths.GetItemsParameters(
            userID: userID,
            locationTypes: input.locationTypes,
            startIndex: startIndex,
            limit: limit
        )
        parameters.enableTotalRecordCount = false
        // The cards show the poster only.
        parameters.imageTypeLimit = 1
        parameters.enableImageTypes = [.primary]
        if let itemFilter = input.watchFilter.itemFilter {
            parameters.filters = [itemFilter]
        }
        switch input.query {
        case .library(let id, let collectionType):
            guard let id else { return nil }
            parameters.parentID = id
            switch collectionType {
            case .movies:
                parameters.isRecursive = true
                parameters.includeItemTypes = [.movie]
            case .tvshows:
                parameters.isRecursive = true
                parameters.includeItemTypes = [.series]
            default:
                parameters.isRecursive = false
            }
        case .favorites(let type):
            parameters.isRecursive = true
            parameters.includeItemTypes = [type]
            parameters.filters = (parameters.filters ?? []) + [.isFavorite]
        }
        return parameters
    }

    static func watchFilterMode(
        query: LibraryItemsModel.Query,
        watchFilter: LibraryItemsModel.WatchFilter
    ) -> WatchFilterMode {
        guard watchFilter == .inProgress else { return .unchanged }
        switch query {
        case .library(_, let collectionType) where collectionType == .movies:
            return .replaceFilters([.isResumable])
        case .library(_, let collectionType) where collectionType == .tvshows:
            return .tvSeriesInProgress
        default:
            return .replaceFilters([.isResumable])
        }
    }

    static func mirrorQuery(
        query: LibraryItemsModel.Query,
        watchFilter: LibraryItemsModel.WatchFilter,
        locationTypes: [LocationType]?,
        cursor: LibraryCursor?,
        limit: Int
    ) -> MirrorLibraryPageQuery? {
        let filter: MirrorWatchFilter = switch watchFilter {
        case .all: .all
        case .unwatched: .unwatched
        case .inProgress: .inProgress
        case .watched: .watched
        }
        switch query {
        case .library(let id, let collectionType):
            guard let id, let collectionType,
                  [.movies, .tvshows, .boxsets].contains(collectionType) else { return nil }
            return MirrorLibraryPageQuery(
                scope: .library(id: id, collectionType: collectionType.rawValue),
                watchFilter: filter,
                locationTypes: locationTypes?.map(\.rawValue),
                cursorSortName: cursor?.sortName,
                cursorID: cursor?.id,
                limit: limit
            )
        case .favorites(let type):
            return MirrorLibraryPageQuery(
                scope: .favorites(type: type.rawValue),
                watchFilter: filter,
                locationTypes: locationTypes?.map(\.rawValue),
                cursorSortName: cursor?.sortName,
                cursorID: cursor?.id,
                limit: limit
            )
        }
    }

    static func localPageOutcome(
        items: some Collection<BaseItemDto>,
        page: MirrorLibraryPage
    ) -> LibraryPageOutcome {
        LibraryPageOutcome(
            lastPageWasFull: page.hasMore,
            totalCount: page.totalCount ?? (page.hasMore ? nil : items.count),
            cursor: nextCursor(from: page.items.last)
        )
    }

    static func serverPageOutcome(
        items: some Collection<BaseItemDto>,
        pageCount: Int,
        totalRecordCount: Int?,
        batchSize: Int
    ) -> LibraryPageOutcome {
        LibraryPageOutcome(
            lastPageWasFull: pageCount >= batchSize,
            totalCount: totalRecordCount ?? items.count,
            cursor: nil
        )
    }

    static func nextCursor(from item: BaseItemDto?) -> LibraryCursor? {
        guard let item, let id = item.id else { return nil }
        return LibraryCursor(sortName: item.sortName ?? item.name ?? "", id: id)
    }

    static func shouldLoadMore(
        at index: Int,
        itemCount: Int,
        hasMore: Bool,
        isLoadingMore: Bool,
        threshold: Int
    ) -> Bool {
        guard hasMore, !isLoadingMore, index >= 0, index < itemCount else { return false }
        return index >= itemCount - threshold
    }
}
