//
//  MirrorDatabase+Reads.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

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
        guard let plan = await libraryPagePlan(for: query) else { return nil }
        var arguments: [(any DatabaseValueConvertible)?] = plan.bindings.map {
            $0 as (any DatabaseValueConvertible)?
        }
        arguments.append(query.limit + 1)
        let items = await queryItemSQL(plan.sql, StatementArguments(arguments))
        let hasMore = items.count > query.limit
        return MirrorLibraryPage(
            items: Array(items.prefix(query.limit)),
            hasMore: hasMore,
            totalCount: hasMore ? nil : items.count
        )
    }

    private func libraryPagePlan(for query: MirrorLibraryPageQuery) async -> MirrorLibraryPagePlan? {
        switch query.scope {
        case .library(let id, let collectionType):
            let librarySynced = await meta("library_synced_\(id)") != nil
            let tvShowsInProgress = collectionType == CollectionType.tvshows.rawValue
                && query.watchFilter == .inProgress
            let detailSynced = tvShowsInProgress
                ? await meta("library_detail_synced_\(id)") != nil
                : false
            let fullSynced = tvShowsInProgress
                ? await meta("last_full_sync") != nil
                : false
            return MirrorLibraryPagePlan.make(
                query: query,
                librarySynced: librarySynced,
                favoritesSynced: false,
                detailSynced: detailSynced,
                fullSynced: fullSynced
            )
        case .favorites:
            let favoritesSynced = await meta("last_favorites_sync") != nil
            return MirrorLibraryPagePlan.make(
                query: query,
                librarySynced: false,
                favoritesSynced: favoritesSynced,
                detailSynced: false,
                fullSynced: false
            )
        }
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

    func boxSetItems(
        boxSetID: String,
        afterItemID: String?,
        limit: Int
    ) async -> MirrorLibraryPage? {
        await read({ database in
            guard try MirrorSQL.meta("boxset_synced_\(boxSetID)", in: database) != nil else { return nil }
            var sql = "SELECT item_id FROM collection_members WHERE collection_id = ?"
            var arguments: [(any DatabaseValueConvertible)?] = [boxSetID]
            if let afterItemID, !afterItemID.isEmpty {
                sql += """
                      AND (sort_index, item_id) > (
                          SELECT sort_index, item_id FROM collection_members
                          WHERE collection_id = ? AND item_id = ?
                      )
                    """
                arguments.append(boxSetID)
                arguments.append(afterItemID)
            }
            sql += "\nORDER BY sort_index ASC, item_id ASC LIMIT ?"
            arguments.append(limit + 1)
            let ids = try String.fetchAll(
                database,
                sql: sql,
                arguments: StatementArguments(arguments)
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
