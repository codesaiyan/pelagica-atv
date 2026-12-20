//
//  MirrorDatabase+Reads.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated private struct LibraryQueryFilter {
    let conditions: [String]
    let bindings: [(any DatabaseValueConvertible)?]
    let isTVShowsInProgress: Bool
}

extension MirrorDatabase {
    func homeSnapshot(continueLimit: Int, hiddenLibraryIDs: Set<String>) async -> MirrorHomeSnapshot? {
        await read({ database in
            guard try MirrorSQL.meta("last_views_sync", in: database) != nil else { return nil }

            let resume = try MirrorSQL.queryItems(
                in: database,
                orderBy: "resume_rank ASC",
                whereClause: "resume_rank IS NOT NULL",
                limit: continueLimit
            )
            let nextUp = try MirrorSQL.queryItems(
                in: database,
                orderBy: "next_up_rank ASC",
                whereClause: "next_up_rank IS NOT NULL",
                limit: continueLimit
            )
            let continueWatching = ContinueWatchingMerge.merge(
                resume: resume,
                nextUp: nextUp,
                limit: continueLimit
            )

            let rows = try MirrorSQL.views(in: database).compactMap { view in
                try Self.homeLibraryRow(for: view, hiddenLibraryIDs: hiddenLibraryIDs, in: database)
            }
            return MirrorHomeSnapshot(continueWatching: continueWatching, libraryRows: rows)
        }, fallback: nil)
    }

    private static func homeLibraryRow(
        for view: MirrorView,
        hiddenLibraryIDs: Set<String>,
        in database: Database
    ) throws -> MirrorLibraryRow? {
        guard view.isSupportedLibrary, !hiddenLibraryIDs.contains(view.id) else { return nil }
        let synced = try MirrorSQL.meta("library_synced_\(view.id)", in: database) != nil
        let homeReady = try MirrorSQL.meta("library_home_ready_\(view.id)", in: database) != nil
        guard synced || homeReady, let collection = view.collection else { return nil }
        let types = MirrorSQL.itemTypes(for: collection)
        let marks = types.map { _ in "?" }.joined(separator: ", ")
        var bindings: [(any DatabaseValueConvertible)?] = [view.id]
        for type in types {
            bindings.append(type)
        }
        // Fetch one extra so Home can tell when a library has more than one row.
        bindings.append(11)
        let items = try MirrorSQL.queryItemSQL(
            database,
            """
            \(MirrorSQL.itemSelect)
            WHERE library_id = ? AND item_type IN (\(marks))
            ORDER BY date_created DESC, id ASC LIMIT ?
            """,
            StatementArguments(bindings)
        )
        return items.isEmpty ? nil : MirrorLibraryRow(view: view, items: items)
    }

    func libraryPage(_ query: MirrorLibraryPageQuery) async -> MirrorLibraryPage? {
        guard let scope = await libraryScopeFilter(for: query),
              let extra = locationAndCursorFilter(for: query) else { return nil }
        var conditions = scope.conditions
        var bindings = scope.bindings
        conditions.append(contentsOf: watchFilterConditions(for: query, tvShowsInProgress: scope.isTVShowsInProgress))
        conditions.append(contentsOf: extra.conditions)
        bindings.append(contentsOf: extra.bindings)
        let whereClause = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        bindings.append(query.limit + 1)
        let sql = "\(MirrorSQL.itemSelect) \(whereClause) ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?"
        let items = await queryItemSQL(sql, StatementArguments(bindings))
        let hasMore = items.count > query.limit
        return MirrorLibraryPage(
            items: Array(items.prefix(query.limit)),
            hasMore: hasMore,
            totalCount: hasMore ? nil : items.count
        )
    }

    private func libraryScopeFilter(for query: MirrorLibraryPageQuery) async -> LibraryQueryFilter? {
        switch query.scope {
        case .library(let id, let collectionType):
            return await libraryFilter(for: query, id: id, collectionType: collectionType)
        case .favorites(let type):
            guard await meta("last_favorites_sync") != nil else { return nil }
            let conditions = ["is_favorite = 1", "item_type = ?"]
            let bindings: [(any DatabaseValueConvertible)?] = [type]
            return LibraryQueryFilter(conditions: conditions, bindings: bindings, isTVShowsInProgress: false)
        }
    }

    private func libraryFilter(
        for query: MirrorLibraryPageQuery,
        id: String,
        collectionType: String?
    ) async -> LibraryQueryFilter? {
        guard let collectionType, let collection = CollectionType(rawValue: collectionType) else { return nil }
        guard await meta("library_synced_\(id)") != nil else { return nil }
        let types = MirrorSQL.itemTypes(for: collection)
        guard !types.isEmpty else { return nil }
        var conditions = ["library_id = ?"]
        var bindings: [(any DatabaseValueConvertible)?] = [id]
        conditions.append("item_type IN (\(types.map { _ in "?" }.joined(separator: ", ")))")
        bindings.append(contentsOf: types)
        let tvShowsInProgress = collection == .tvshows && query.watchFilter == .inProgress
        if tvShowsInProgress {
            let detailSynced = await meta("library_detail_synced_\(id)") != nil
            let alreadyWarm = await meta("last_full_sync") != nil
            guard detailSynced || alreadyWarm else { return nil }
        }
        return LibraryQueryFilter(conditions: conditions, bindings: bindings, isTVShowsInProgress: tvShowsInProgress)
    }

    private func watchFilterConditions(for query: MirrorLibraryPageQuery, tvShowsInProgress: Bool) -> [String] {
        switch query.watchFilter {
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

    private func locationAndCursorFilter(
        for query: MirrorLibraryPageQuery
    ) -> (conditions: [String], bindings: [(any DatabaseValueConvertible)?])? {
        var conditions: [String] = []
        var bindings: [(any DatabaseValueConvertible)?] = []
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

    func favorites(type: String, limit: Int) async -> [BaseItemDto]? {
        guard await meta("last_favorites_sync") != nil else { return nil }
        return await queryItemSQL(
            """
            \(MirrorSQL.itemSelect)
            WHERE is_favorite = 1 AND item_type = ?
            ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?
            """,
            [type, limit]
        )
    }

    func item(id: String) async -> BaseItemDto? {
        let items = await queryItemSQL("\(MirrorSQL.itemSelect) WHERE id = ? LIMIT 1", [id])
        return items.first
    }

    /// Series children are only complete after the TV library's detail walk.
    private nonisolated static func seriesDetailSynced(seriesID: String, in database: Database) throws -> Bool {
        guard let libraryID = try String.fetchOne(
            database,
            sql: "SELECT library_id FROM items WHERE id = ?",
            arguments: [seriesID]
        ) else { return false }
        if try MirrorSQL.meta("library_detail_synced_\(libraryID)", in: database) != nil { return true }
        return try MirrorSQL.meta("last_full_sync", in: database) != nil
    }

    func seasons(seriesID: String) async -> [BaseItemDto]? {
        await read({ database in
            guard try Self.seriesDetailSynced(seriesID: seriesID, in: database) else { return nil }
            let items = try MirrorSQL.queryItemSQL(
                database,
                """
                \(MirrorSQL.itemSelect)
                WHERE item_type = 'Season' AND (series_id = ? OR (series_id IS NULL AND parent_id = ?))
                ORDER BY index_number ASC, sort_name COLLATE NOCASE ASC, id ASC
                """,
                [seriesID, seriesID]
            )
            return items.isEmpty ? nil : items
        }, fallback: nil)
    }

    func episodes(seriesID: String, seasonID: String) async -> [BaseItemDto]? {
        await read({ database in
            let season = try Row.fetchOne(
                database,
                sql: "SELECT series_id, index_number FROM items WHERE id = ? AND item_type = 'Season'",
                arguments: [seasonID]
            )
            let storedSeries: String? = season?["series_id"]
            let resolvedSeries = storedSeries ?? seriesID
            guard try Self.seriesDetailSynced(seriesID: resolvedSeries, in: database) else { return nil }
            let seasonIndex: Int? = season?["index_number"]
            let items: [BaseItemDto]
            if let seasonIndex {
                items = try MirrorSQL.queryItemSQL(
                    database,
                    """
                    \(MirrorSQL.itemSelect)
                    WHERE item_type = 'Episode' AND series_id = ?
                      AND (parent_index_number = ? OR (parent_index_number IS NULL AND parent_id = ?))
                    ORDER BY index_number ASC, id ASC
                    """,
                    [resolvedSeries, seasonIndex, seasonID]
                )
            } else {
                items = try MirrorSQL.queryItemSQL(
                    database,
                    """
                    \(MirrorSQL.itemSelect)
                    WHERE item_type = 'Episode' AND (season_id = ? OR parent_id = ?)
                    ORDER BY parent_index_number ASC, index_number ASC, id ASC
                    """,
                    [seasonID, seasonID]
                )
            }
            return items.isEmpty ? nil : items
        }, fallback: nil)
    }

    func nextEpisode(seriesID: String) async -> BaseItemDto? {
        await read({ database in
            let ranked = try MirrorSQL.queryItemSQL(
                database,
                """
                \(MirrorSQL.itemSelect)
                WHERE item_type = 'Episode' AND series_id = ? AND next_up_rank IS NOT NULL
                ORDER BY next_up_rank ASC, id ASC LIMIT 1
                """,
                [seriesID]
            )
            if let first = ranked.first { return first }
            return try MirrorSQL.queryItemSQL(
                database,
                """
                \(MirrorSQL.itemSelect)
                WHERE item_type = 'Episode' AND series_id = ?
                ORDER BY parent_index_number ASC, index_number ASC, id ASC LIMIT 1
                """,
                [seriesID]
            ).first
        }, fallback: nil)
    }

    func boxSetItems(boxSetID: String, offset: Int, limit: Int) async -> MirrorLibraryPage? {
        await read({ database in
            guard try MirrorSQL.meta("boxset_synced_\(boxSetID)", in: database) != nil else { return nil }
            let ids = try String.fetchAll(
                database,
                sql: """
                    SELECT item_id FROM collection_members WHERE collection_id = ?
                    ORDER BY sort_index ASC, item_id ASC LIMIT ? OFFSET ?
                    """,
                arguments: [boxSetID, limit + 1, offset]
            )
            let hasMore = ids.count > limit
            let pageIDs = Array(ids.prefix(limit))
            guard !pageIDs.isEmpty else {
                return MirrorLibraryPage(items: [], hasMore: false, totalCount: nil)
            }
            let marks = pageIDs.map { _ in "?" }.joined(separator: ", ")
            let items = try MirrorSQL.queryItemSQL(
                database,
                "\(MirrorSQL.itemSelect) WHERE id IN (\(marks))",
                StatementArguments(pageIDs)
            )
            let byID = Dictionary(uniqueKeysWithValues: items.compactMap { item in
                item.id.map { ($0, item) }
            })
            return MirrorLibraryPage(
                items: pageIDs.compactMap { byID[$0] },
                hasMore: hasMore,
                totalCount: nil
            )
        }, fallback: nil)
    }

    func itemCount(libraryID: String, itemTypes: [String]) async -> Int {
        guard !itemTypes.isEmpty else { return 0 }
        let marks = itemTypes.map { _ in "?" }.joined(separator: ", ")
        var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
        for type in itemTypes {
            bindings.append(type)
        }
        let arguments = StatementArguments(bindings)
        return await read({ database in
            try Int.fetchOne(
                database,
                sql: "SELECT COUNT(*) FROM items WHERE library_id = ? AND item_type IN (\(marks))",
                arguments: arguments
            ) ?? 0
        }, fallback: 0)
    }

    func latestDateCreated(libraryID: String, itemTypes: [String]) async -> Double? {
        guard !itemTypes.isEmpty else { return nil }
        let marks = itemTypes.map { _ in "?" }.joined(separator: ", ")
        var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
        for type in itemTypes {
            bindings.append(type)
        }
        let arguments = StatementArguments(bindings)
        return await read({ database in
            try Double.fetchOne(
                database,
                sql: "SELECT MAX(date_created) FROM items WHERE library_id = ? AND item_type IN (\(marks))",
                arguments: arguments
            )
        }, fallback: nil)
    }

    private func queryItemSQL(_ sql: String, _ arguments: StatementArguments = []) async -> [BaseItemDto] {
        await read({ database in
            try MirrorSQL.queryItemSQL(database, sql, arguments)
        }, fallback: [])
    }
}
