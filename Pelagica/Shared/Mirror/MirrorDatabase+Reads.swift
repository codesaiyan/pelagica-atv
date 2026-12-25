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

    /// First Home quick rows for a library whose full walk has not finished yet.
    func homeQuickItems(libraryID: String, collectionType: String) async -> [BaseItemDto]? {
        await read({ database -> [BaseItemDto]? in
            guard try MirrorSQL.meta("library_home_ready_\(libraryID)", in: database) != nil,
                  try MirrorSQL.meta("library_synced_\(libraryID)", in: database) == nil,
                  let view = try MirrorSQL.views(in: database).first(where: { $0.id == libraryID }),
                  let collection = view.collection,
                  collection.rawValue == collectionType,
                  view.isSupportedLibrary else { return nil }
            let types = MirrorSQL.itemTypes(for: collection)
            let marks = types.map { _ in "?" }.joined(separator: ", ")
            var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
            for type in types {
                bindings.append(type)
            }
            bindings.append(MirrorSyncEngine.homeQuickLimit)
            let items = try MirrorSQL.queryItemSQL(
                database,
                """
                \(MirrorSQL.itemSelect)
                WHERE library_id = ? AND item_type IN (\(marks))
                ORDER BY date_created DESC, id ASC LIMIT ?
                """,
                StatementArguments(bindings)
            )
            return items.isEmpty ? nil : items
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
        await read({ database -> MirrorLibraryPage? in
            let plan: MirrorLibraryPagePlan?
            switch query.scope {
            case .library(let id, let collectionType):
                let librarySynced = try MirrorSQL.meta("library_synced_\(id)", in: database) != nil
                let tvShowsInProgress = collectionType == CollectionType.tvshows.rawValue
                    && query.watchFilter == .inProgress
                let detailSynced = tvShowsInProgress
                    ? try MirrorSQL.meta("library_detail_synced_\(id)", in: database) != nil
                    : false
                let fullSynced = tvShowsInProgress
                    ? try MirrorSQL.meta("last_full_sync", in: database) != nil
                    : false
                plan = MirrorLibraryPagePlan.make(
                    query: query,
                    librarySynced: librarySynced,
                    favoritesSynced: false,
                    detailSynced: detailSynced,
                    fullSynced: fullSynced
                )
            case .favorites:
                let favoritesSynced = try MirrorSQL.meta("last_favorites_sync", in: database) != nil
                plan = MirrorLibraryPagePlan.make(
                    query: query,
                    librarySynced: false,
                    favoritesSynced: favoritesSynced,
                    detailSynced: false,
                    fullSynced: false
                )
            }
            guard let plan else { return nil }
            var arguments: [(any DatabaseValueConvertible)?] = plan.bindings.map {
                $0 as (any DatabaseValueConvertible)?
            }
            arguments.append(query.limit + 1)
            let items = try MirrorSQL.queryItemSQL(database, plan.sql, StatementArguments(arguments))
            let hasMore = items.count > query.limit
            return MirrorLibraryPage(
                items: Array(items.prefix(query.limit)),
                hasMore: hasMore,
                totalCount: hasMore ? nil : items.count
            )
        }, fallback: nil)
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
        await read({ database -> BaseItemDto? in
            guard var item = try MirrorSQL.queryItemSQL(
                database,
                "\(MirrorSQL.itemSelect) WHERE id = ? LIMIT 1",
                [id]
            ).first else { return nil }
            let castLoaded = try Int.fetchOne(
                database,
                sql: "SELECT 1 FROM item_cast WHERE item_id = ? AND sort_index = -1",
                arguments: [id]
            ) != nil
            guard castLoaded else { return item }
            let castRows = try Row.fetchAll(
                database,
                sql: """
                    SELECT person_id, name, role, image_tag FROM item_cast
                    WHERE item_id = ? AND sort_index >= 0 ORDER BY sort_index ASC
                    """,
                arguments: [id]
            ).compactMap { MirrorCastMember(row: $0) }
            item.people = castRows.map { member in
                BaseItemPerson(
                    id: member.id,
                    name: member.name,
                    primaryImageTag: member.imageTag,
                    role: member.role
                )
            }
            return item
        }, fallback: nil)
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

    func libraryStats(libraryID: String, itemTypes: [String]) async -> (count: Int, newest: Double?) {
        guard !itemTypes.isEmpty else { return (0, nil) }
        let marks = itemTypes.map { _ in "?" }.joined(separator: ", ")
        var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
        for type in itemTypes {
            bindings.append(type)
        }
        let arguments = StatementArguments(bindings)
        return await read({ database in
            let row = try Row.fetchOne(
                database,
                sql: """
                    SELECT COUNT(*) AS item_count, MAX(date_created) AS newest
                    FROM items WHERE library_id = ? AND item_type IN (\(marks))
                    """,
                arguments: arguments
            )
            let count: Int = row?["item_count"] ?? 0
            let newest: Double? = row?["newest"]
            return (count, newest)
        }, fallback: (0, nil))
    }

    private func queryItemSQL(_ sql: String, _ arguments: StatementArguments = []) async -> [BaseItemDto] {
        await read({ database in
            try MirrorSQL.queryItemSQL(database, sql, arguments)
        }, fallback: [])
    }
}
