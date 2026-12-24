//
//  MirrorDatabase+Writes.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

extension MirrorDatabase {

    // MARK: - Writes

    func enrichItem(_ dto: BaseItemDto, libraryID: String?, fetchStartedAt: Date = Date()) async -> Bool {
        let encoder = MirrorJSON.makeEncoder()
        guard let record = MirrorItemRecord(dto: dto, libraryID: libraryID, encoder: encoder) else {
            return false
        }
        return await upsert([record], fetchStartedAt: fetchStartedAt)
    }

    func upsert(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        await upsertChanges(records, fetchStartedAt: fetchStartedAt) != nil
    }

    /// Returns nil on failure, false when no row changed, and true when at least one row changed.
    func upsertChanges(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool? {
        guard !records.isEmpty else { return false }
        let fetchMillis = Int64((fetchStartedAt.timeIntervalSince1970 * 1000).rounded(.down))
        let now = Date()
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > now }
        let records = records.filter { record in
            guard let until = pendingLocalWrites[record.id] else { return true }
            return until <= fetchStartedAt
        }
        guard !records.isEmpty else { return false }

        let result = await writeResult { database -> Bool in
            var changed = false
            for record in records {
                guard try MirrorSQL.upsert(
                    record,
                    updatedAt: fetchMillis,
                    skipUnchanged: true,
                    in: database
                ) else { continue }
                changed = true
            }
            return changed
        }
        if result == true { emit(.items) }
        return result
    }

    func replaceResume(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        await upsertRanked(records, column: "resume_rank", fetchStartedAt: fetchStartedAt)
    }

    func replaceNextUp(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        await upsertRanked(records, column: "next_up_rank", fetchStartedAt: fetchStartedAt)
    }

    func upsertRanked(
        _ records: [MirrorItemRecord],
        column: String,
        fetchStartedAt: Date
    ) async -> Bool {
        let millis = Int64((fetchStartedAt.timeIntervalSince1970 * 1000).rounded(.down))
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > Date() }
        let pending = Set(pendingLocalWrites.filter { $0.value > fetchStartedAt }.keys)
        let result = await writeResult { database -> Bool in
            try MirrorSQL.replaceTempIDs(records.map(\.id), in: "incoming_ranked", database: database)
            try database.execute(
                sql: """
                    UPDATE items SET \(column) = NULL
                    WHERE \(column) IS NOT NULL AND id NOT IN (SELECT id FROM incoming_ranked)
                    """
            )
            var changed = database.changesCount > 0
            for (index, record) in records.enumerated() {
                if pending.contains(record.id) {
                    // Keep local user data during the pending-write window, but still assign
                    // the server's rank so the item stays in Continue Watching.
                    try database.execute(
                        sql: "UPDATE items SET \(column) = ? WHERE id = ? AND \(column) IS NOT ?",
                        arguments: [index, record.id, index]
                    )
                    if database.changesCount > 0 { changed = true }
                    continue
                }
                let ranked: MirrorItemRecord
                if column == "resume_rank" {
                    ranked = MirrorItemRecord(
                        dtoRecord: record, resumeRank: index, nextUpRank: record.nextUpRank
                    )
                } else {
                    ranked = MirrorItemRecord(
                        dtoRecord: record, resumeRank: record.resumeRank, nextUpRank: index
                    )
                }
                // Move the rank first, then let the guarded upsert write only real data changes.
                // A rank-only move then leaves the DTO blob untouched.
                try database.execute(
                    sql: "UPDATE items SET \(column) = ?, updated_at = ? WHERE id = ? AND \(column) IS NOT ?",
                    arguments: [index, millis, record.id, index]
                )
                if database.changesCount > 0 { changed = true }
                if try MirrorSQL.upsert(ranked, updatedAt: millis, skipUnchanged: true, in: database) {
                    changed = true
                }
            }
            try database.execute(sql: "DELETE FROM incoming_ranked")
            return changed
        }
        if result == true { emit(.continueWatching) }
        return result != nil
    }

    func maxItemRowID() async -> Int64 {
        await read({ database in
            try Int64.fetchOne(database, sql: "SELECT COALESCE(MAX(rowid), 0) FROM items") ?? 0
        }, fallback: 0)
    }

    /// Deletes items and all rows under them (parent, series, season), returning ids that vanished.
    func removeItems(ids: [String]) async -> [String] {
        guard !ids.isEmpty else { return [] }
        let result = await writeResult { database -> [String] in
            var toDelete = Set(ids)
            var frontier = Array(ids)
            while !frontier.isEmpty {
                var found = Set<String>()
                for column in ["parent_id", "series_id", "season_id"] {
                    for start in stride(from: 0, to: frontier.count, by: 500) {
                        let chunk = Array(frontier[start..<min(start + 500, frontier.count)])
                        let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                        let rows = try String.fetchAll(
                            database,
                            sql: "SELECT id FROM items WHERE \(column) IN (\(marks))",
                            arguments: StatementArguments(chunk)
                        )
                        found.formUnion(rows)
                    }
                }
                frontier = Array(found.subtracting(toDelete))
                toDelete.formUnion(frontier)
            }
            return try MirrorSQL.deleteItems(Array(toDelete), in: database)
        }
        let removed = result ?? []
        if !removed.isEmpty { emit(.items) }
        return removed
    }

    func pruneLibrary(
        libraryID: String,
        keeping ids: Set<String>,
        sinceRowID: Int64,
        itemTypes: [String]? = nil
    ) async -> Bool {
        let types = itemTypes ?? []
        let result = await writeResult { database -> Int in
            try MirrorSQL.replaceTempIDs(ids, in: "prune_keep", database: database)
            var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
            var typeClause = ""
            if !types.isEmpty {
                typeClause = " AND item_type IN (\(types.map { _ in "?" }.joined(separator: ", ")))"
                bindings.append(contentsOf: types)
            }
            bindings.append(sinceRowID)
            let pruneSubquery = """
                SELECT id FROM items
                WHERE library_id = ?\(typeClause) AND rowid <= ?
                  AND id NOT IN (SELECT id FROM prune_keep)
                """
            let arguments = StatementArguments(bindings)
            try database.execute(
                sql: "DELETE FROM item_cast WHERE item_id IN (\(pruneSubquery))",
                arguments: arguments
            )
            try database.execute(
                sql: """
                    DELETE FROM collection_members
                    WHERE collection_id IN (\(pruneSubquery)) OR item_id IN (\(pruneSubquery))
                    """,
                arguments: StatementArguments(bindings + bindings)
            )
            try database.execute(
                sql: """
                    DELETE FROM items
                    WHERE library_id = ?\(typeClause) AND rowid <= ?
                      AND id NOT IN (SELECT id FROM prune_keep)
                    """,
                arguments: arguments
            )
            let deleted = database.changesCount
            try database.execute(sql: "DELETE FROM prune_keep")
            return deleted
        }
        if let removed = result, removed > 0 { emit(.library(libraryID)) }
        return result != nil
    }

    // MARK: - Cold slice seen ids

    func addSeenIDs(libraryID: String, itemIDs: [String]) async -> Bool {
        guard !itemIDs.isEmpty else { return true }
        return await write { database in
            for start in stride(from: 0, to: itemIDs.count, by: 400) {
                let chunk = Array(itemIDs[start..<min(start + 400, itemIDs.count)])
                let marks = chunk.map { _ in "(?, ?)" }.joined(separator: ", ")
                var arguments: [(any DatabaseValueConvertible)?] = []
                arguments.reserveCapacity(chunk.count * 2)
                for id in chunk {
                    arguments.append(libraryID)
                    arguments.append(id)
                }
                try database.execute(
                    sql: "INSERT OR IGNORE INTO sync_seen (library_id, item_id) VALUES \(marks)",
                    arguments: StatementArguments(arguments)
                )
            }
        }
    }

    func seenIDs(libraryID: String) async -> Set<String> {
        await read({ database in
            Set(try String.fetchAll(
                database,
                sql: "SELECT item_id FROM sync_seen WHERE library_id = ?",
                arguments: [libraryID]
            ))
        }, fallback: [])
    }

    func clearSeenIDs(libraryID: String) async {
        _ = await write { database in
            try database.execute(sql: "DELETE FROM sync_seen WHERE library_id = ?", arguments: [libraryID])
        }
    }

    func boxSetIDs(libraryID: String) async -> [String] {
        await read({ database in
            try String.fetchAll(
                database,
                sql: """
                    SELECT id FROM items WHERE parent_id = ? AND item_type = 'BoxSet'
                    ORDER BY sort_name COLLATE NOCASE ASC, id ASC
                    """,
                arguments: [libraryID]
            )
        }, fallback: [])
    }

    /// Replaces one BoxSet's complete member list in server curation order.
    func setCollectionMembers(collectionID: String, members: [(String, Int)]) async -> Bool {
        let result = await writeResult { database -> Bool in
            let existingRows = try Row.fetchAll(
                database,
                sql: "SELECT item_id, sort_index FROM collection_members WHERE collection_id = ?",
                arguments: [collectionID]
            )
            var existing: [String: Int] = [:]
            for row in existingRows {
                let itemID: String = row["item_id"]
                let sortIndex: Int? = row["sort_index"]
                existing[itemID] = sortIndex ?? -1
            }
            var incoming: [String: Int] = [:]
            for (itemID, sortIndex) in members {
                incoming[itemID] = sortIndex
            }
            let changed = existing != incoming
            if changed {
                let removed = existing.keys.filter { incoming[$0] == nil }
                for start in stride(from: 0, to: removed.count, by: 400) {
                    let chunk = Array(removed[start..<min(start + 400, removed.count)])
                    let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                    try database.execute(
                        sql: "DELETE FROM collection_members WHERE collection_id = ? AND item_id IN (\(marks))",
                        arguments: StatementArguments([collectionID] + chunk)
                    )
                }
                for (itemID, sortIndex) in members where existing[itemID] != sortIndex {
                    try database.execute(
                        sql: """
                            INSERT INTO collection_members (collection_id, item_id, sort_index) VALUES (?, ?, ?)
                            ON CONFLICT(collection_id, item_id) DO UPDATE SET sort_index = excluded.sort_index
                            """,
                        arguments: [collectionID, itemID, sortIndex]
                    )
                }
            }
            try database.execute(
                sql: """
                    INSERT INTO meta (key, value) VALUES (?, ?)
                    ON CONFLICT(key) DO UPDATE SET value = excluded.value
                    WHERE meta.value IS NOT excluded.value
                    """,
                arguments: ["boxset_synced_\(collectionID)", "1"]
            )
            return changed
        }
        if result == true { emit(.items) }
        return result != nil
    }

}
