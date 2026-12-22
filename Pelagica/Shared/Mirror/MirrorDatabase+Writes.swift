//
//  MirrorDatabase+Writes.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

extension MirrorDatabase {

    // MARK: - Writes

    func upsert(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        guard !records.isEmpty else { return true }
        let fetchMillis = Int64((fetchStartedAt.timeIntervalSince1970 * 1000).rounded(.down))
        let now = Date()
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > now }
        let records = records.filter { record in
            guard let until = pendingLocalWrites[record.id] else { return true }
            return until <= fetchStartedAt
        }
        guard !records.isEmpty else { return true }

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
        return result != nil
    }

    func replaceResume(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        await upsertRanked(
            records,
            column: "resume_rank",
            reset: "UPDATE items SET resume_rank = NULL WHERE resume_rank IS NOT NULL",
            fetchStartedAt: fetchStartedAt
        )
    }

    func replaceNextUp(_ records: [MirrorItemRecord], fetchStartedAt: Date) async -> Bool {
        await upsertRanked(
            records,
            column: "next_up_rank",
            reset: "UPDATE items SET next_up_rank = NULL WHERE next_up_rank IS NOT NULL",
            fetchStartedAt: fetchStartedAt
        )
    }

    func upsertRanked(
        _ records: [MirrorItemRecord],
        column: String,
        reset: String,
        fetchStartedAt: Date
    ) async -> Bool {
        let millis = Int64((fetchStartedAt.timeIntervalSince1970 * 1000).rounded(.down))
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > Date() }
        let pending = Set(pendingLocalWrites.filter { $0.value > fetchStartedAt }.keys)
        let result = await writeResult { database -> Bool in
            try database.execute(sql: reset)
            var changed = database.changesCount > 0
            for (index, record) in records.enumerated() {
                if pending.contains(record.id) {
                    // Keep local user data during the pending-write window, but still assign
                    // the server's rank so the item stays in Continue Watching.
                    try database.execute(
                        sql: "UPDATE items SET \(column) = ? WHERE id = ?",
                        arguments: [index, record.id]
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
                if try MirrorSQL.upsert(ranked, updatedAt: millis, skipUnchanged: false, in: database) {
                    changed = true
                }
            }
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
            var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
            var typeClause = ""
            if !types.isEmpty {
                typeClause = " AND item_type IN (\(types.map { _ in "?" }.joined(separator: ", ")))"
                bindings.append(contentsOf: types)
            }
            let local = try Row.fetchAll(
                database,
                sql: "SELECT rowid, id FROM items WHERE library_id = ?" + typeClause,
                arguments: StatementArguments(bindings)
            )
            var deleteIDs: [String] = []
            for row in local {
                let rowid: Int64 = row["rowid"]
                let id: String = row["id"]
                if ids.contains(id) || rowid > sinceRowID { continue }
                deleteIDs.append(id)
            }
            return try MirrorSQL.deleteItems(deleteIDs, in: database).count
        }
        if let removed = result, removed > 0 { emit(.library(libraryID)) }
        return result != nil
    }

    // MARK: - Cold slice seen ids

    func addSeenIDs(libraryID: String, itemIDs: [String]) async -> Bool {
        guard !itemIDs.isEmpty else { return true }
        return await write { database in
            for id in itemIDs {
                try database.execute(
                    sql: "INSERT OR IGNORE INTO sync_seen (library_id, item_id) VALUES (?, ?)",
                    arguments: [libraryID, id]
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
                for start in stride(from: 0, to: removed.count, by: 500) {
                    let chunk = Array(removed[start..<min(start + 500, removed.count)])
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
                    """,
                arguments: ["boxset_synced_\(collectionID)", "1"]
            )
            return changed
        }
        if result == true { emit(.items) }
        return result != nil
    }

}
