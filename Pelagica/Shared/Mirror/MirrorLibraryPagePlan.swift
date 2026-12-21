//
//  MirrorLibraryPagePlan.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure SQL filter plan for one library or favorites page.
nonisolated struct MirrorLibraryPagePlan: Equatable, Sendable {
    let whereClause: String
    let bindings: [String]
    let isTVShowsInProgress: Bool

    var sql: String {
        "\(MirrorSQL.itemSelect) \(whereClause) ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?"
    }

    static func make(
        query: MirrorLibraryPageQuery,
        librarySynced: Bool,
        favoritesSynced: Bool,
        detailSynced: Bool,
        fullSynced: Bool
    ) -> MirrorLibraryPagePlan? {
        var conditions: [String] = []
        var bindings: [String] = []
        var isTVShowsInProgress = false

        switch query.scope {
        case .library(let id, let collectionType):
            guard librarySynced,
                  let collectionType,
                  let collection = CollectionType(rawValue: collectionType) else { return nil }
            let types = MirrorSQL.itemTypes(for: collection)
            guard !types.isEmpty else { return nil }
            conditions.append("library_id = ?")
            bindings.append(id)
            let marks = types.map { _ in "?" }.joined(separator: ", ")
            conditions.append("item_type IN (\(marks))")
            bindings.append(contentsOf: types)
            isTVShowsInProgress = collection == .tvshows && query.watchFilter == .inProgress
            if isTVShowsInProgress, !detailSynced, !fullSynced { return nil }
        case .favorites(let type):
            guard favoritesSynced else { return nil }
            conditions = ["is_favorite = 1", "item_type = ?"]
            bindings = [type]
        }

        conditions.append(contentsOf: watchFilterConditions(
            for: query.watchFilter,
            tvShowsInProgress: isTVShowsInProgress
        ))
        guard let extra = locationAndCursorFilter(for: query) else { return nil }
        conditions.append(contentsOf: extra.conditions)
        bindings.append(contentsOf: extra.bindings)

        let whereClause = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        return MirrorLibraryPagePlan(
            whereClause: whereClause,
            bindings: bindings,
            isTVShowsInProgress: isTVShowsInProgress
        )
    }

    private static func watchFilterConditions(
        for watchFilter: MirrorWatchFilter,
        tvShowsInProgress: Bool
    ) -> [String] {
        switch watchFilter {
        case .all:
            return []
        case .unwatched:
            return ["played = 0"]
        case .watched:
            return ["played = 1"]
        case .inProgress:
            if tvShowsInProgress {
                return [
                    "EXISTS (SELECT 1 FROM items ep WHERE ep.series_id = items.id " +
                        "AND ep.item_type = 'Episode' AND ep.played = 0 " +
                        "AND ep.playback_position_ticks > 0)"
                ]
            }
            return ["played = 0 AND playback_position_ticks > 0"]
        }
    }

    private static func locationAndCursorFilter(
        for query: MirrorLibraryPageQuery
    ) -> (conditions: [String], bindings: [String])? {
        var conditions: [String] = []
        var bindings: [String] = []
        if let locationTypes = query.locationTypes {
            guard locationTypes.allSatisfy({ $0 == LocationType.fileSystem.rawValue }) else { return nil }
            conditions.append("location_type = ?")
            bindings.append(LocationType.fileSystem.rawValue)
        }
        if let cursorSortName = query.cursorSortName, let cursorID = query.cursorID {
            conditions.append(
                "(sort_name COLLATE NOCASE > ? COLLATE NOCASE " +
                    "OR (sort_name = ? COLLATE NOCASE AND id > ?))"
            )
            bindings.append(cursorSortName)
            bindings.append(cursorSortName)
            bindings.append(cursorID)
        }
        return (conditions, bindings)
    }
}
