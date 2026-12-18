//
//  MirrorDatabase.swift
//  Pelagica
//
//  Disposable SQLite mirror per profile. GRDB writer and reader pool in WAL
//  mode. All work runs on this actor, off the main actor.
//

import Foundation
import GRDB
import JellyfinAPI

private nonisolated enum MirrorSchema {
    static let version = 3

    static let tables = """
    CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT
    );

    CREATE TABLE IF NOT EXISTS views (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        collection_type TEXT,
        item_type TEXT,
        sort_index INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS items (
        id TEXT PRIMARY KEY,
        parent_id TEXT,
        library_id TEXT,
        series_id TEXT,
        season_id TEXT,
        item_type TEXT NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        sort_name TEXT NOT NULL DEFAULT '',
        index_number INTEGER,
        parent_index_number INTEGER,
        production_year INTEGER,
        premiere_date REAL,
        runtime_ticks INTEGER,
        date_created REAL,
        played INTEGER NOT NULL DEFAULT 0,
        playback_position_ticks INTEGER NOT NULL DEFAULT 0,
        play_count INTEGER NOT NULL DEFAULT 0,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        unplayed_item_count INTEGER,
        primary_tag TEXT,
        backdrop_tag TEXT,
        thumb_tag TEXT,
        logo_tag TEXT,
        series_primary_tag TEXT,
        parent_backdrop_item_id TEXT,
        parent_backdrop_tag TEXT,
        parent_thumb_item_id TEXT,
        parent_thumb_tag TEXT,
        overview TEXT,
        is_virtual INTEGER NOT NULL DEFAULT 0,
        series_name TEXT,
        series_status TEXT,
        location_type TEXT,
        path TEXT,
        last_played_date REAL,
        resume_rank INTEGER,
        next_up_rank INTEGER,
        dto BLOB NOT NULL,
        updated_at INTEGER NOT NULL
    );

    CREATE INDEX IF NOT EXISTS idx_items_browse
        ON items(parent_id, item_type, sort_name COLLATE NOCASE, id);
    CREATE INDEX IF NOT EXISTS idx_items_latest
        ON items(library_id, item_type, date_created DESC, id);
    CREATE INDEX IF NOT EXISTS idx_items_series
        ON items(series_id, parent_index_number, index_number);
    CREATE INDEX IF NOT EXISTS idx_items_parent_order
        ON items(parent_id, parent_index_number, index_number);

    CREATE TABLE IF NOT EXISTS collection_members (
        collection_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        sort_index INTEGER,
        PRIMARY KEY (collection_id, item_id)
    );

    CREATE TABLE IF NOT EXISTS sync_seen (
        library_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        PRIMARY KEY (library_id, item_id)
    );
    """

    /// Built off the launch path after sync, like Jellybeam's deferred index groups.
    static let deferredIndexes = """
    CREATE INDEX IF NOT EXISTS idx_items_resume
        ON items(last_played_date DESC, id) WHERE resume_rank IS NOT NULL;
    CREATE INDEX IF NOT EXISTS idx_items_next_up
        ON items(next_up_rank ASC, id) WHERE next_up_rank IS NOT NULL;
    CREATE INDEX IF NOT EXISTS idx_items_grid
        ON items(library_id, item_type, sort_name COLLATE NOCASE, id);
    CREATE INDEX IF NOT EXISTS idx_items_favorite
        ON items(item_type, sort_name COLLATE NOCASE, id) WHERE is_favorite = 1;
    CREATE INDEX IF NOT EXISTS idx_collection_members_order
        ON collection_members(collection_id, sort_index);
    """

    static let fts = """
    CREATE VIRTUAL TABLE IF NOT EXISTS items_fts USING fts5(
        name,
        original_title,
        series_name,
        content='',
        tokenize='unicode61 remove_diacritics 2'
    );
    """
}

private nonisolated enum MirrorLog {
    static func error(_ error: Error) {
        print("Pelagica mirror: \(error)")
    }
}

nonisolated enum MirrorDatabaseError: Error {
    case openFailed(String)
}

actor MirrorDatabase {
    private let pool: DatabasePool
    private let ftsAvailable: Bool
    private var pendingLocalWrites: [String: Date] = [:]
    private var changeContinuation: AsyncStream<MirrorChange.Kind>.Continuation?

    init(profileID: UUID) throws {
        let url = Self.fileURL(profileID)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        do {
            let opened = try Self.open(url: url, profileID: profileID)
            pool = opened.0
            ftsAvailable = opened.1
        } catch {
            Self.removeFiles(profileID: profileID)
            let opened = try Self.open(url: url, profileID: profileID)
            pool = opened.0
            ftsAvailable = opened.1
        }
    }

    private static func open(url: URL, profileID: UUID) throws -> (DatabasePool, Bool) {
        let path = url.path

        if FileManager.default.fileExists(atPath: path) {
            var probeConfig = Configuration()
            probeConfig.readonly = true
            let version: String? = try? DatabaseQueue(path: path, configuration: probeConfig).read { db in
                try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = 'schema_version'")
            }
            if version != String(MirrorSchema.version) {
                Self.removeFiles(profileID: profileID)
            }
        }

        var config = Configuration()
        config.maximumReaderCount = 4
        config.busyMode = .timeout(2)
        config.prepareDatabase { db in
            if db.configuration.readonly {
                try db.execute(sql: "PRAGMA mmap_size=134217728")
            }
        }

        let pool = try DatabasePool(path: path, configuration: config)
        do {
            try pool.write { db in
                try db.execute(sql: MirrorSchema.tables)
                try db.execute(
                    sql: "INSERT INTO meta (key, value) VALUES ('schema_version', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                    arguments: [String(MirrorSchema.version)]
                )
            }
        } catch {
            throw MirrorDatabaseError.openFailed(String(describing: error))
        }

        let ftsAvailable = (try? pool.write { db in
            try db.execute(sql: MirrorSchema.fts)
        }) != nil
        Self.hardenPermissions(url: url)
        return (pool, ftsAvailable)
    }

    /// Mirrors Jellybeam: owner-only permissions on the db and its sidecar files.
    private static func hardenPermissions(url: URL) {
        for suffix in ["", "-wal", "-shm", "-journal"] {
            let path = url.path + suffix
            if FileManager.default.fileExists(atPath: path) {
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            }
        }
    }

    // MARK: - Access

    private func read<T: Sendable>(
        _ body: @escaping @Sendable (Database) throws -> T,
        fallback: T
    ) async -> T {
        do {
            return try await pool.read(body)
        } catch {
            MirrorLog.error(error)
            return fallback
        }
    }

    /// Runs one write transaction. GRDB commits on success and rolls back on error.
    private func write(_ body: @escaping @Sendable (Database) throws -> Void) async -> Bool {
        do {
            try await pool.write(body)
            return true
        } catch {
            MirrorLog.error(error)
            return false
        }
    }

    /// Runs one write transaction and returns its result, or nil on failure.
    private func writeResult<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async -> T? {
        do {
            return try await pool.write(body)
        } catch {
            MirrorLog.error(error)
            return nil
        }
    }

    // MARK: - Changes

    /// Commit-ordered change feed from the writer, like Jellybeam's broadcast feed.
    func changes() -> AsyncStream<MirrorChange.Kind> {
        changeContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: MirrorChange.Kind.self, bufferingPolicy: .bufferingNewest(64))
        changeContinuation = continuation
        return stream
    }

    private func emit(_ kind: MirrorChange.Kind) {
        changeContinuation?.yield(kind)
    }

    // MARK: - Files

    static func directory() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return caches.appendingPathComponent("PelagicaMirror", isDirectory: true)
    }

    static func fileURL(_ profileID: UUID) -> URL {
        directory().appendingPathComponent("\(profileID.uuidString).sqlite")
    }

    static func removeFiles(profileID: UUID) {
        let url = fileURL(profileID)
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
    }

    static func removeAllFiles() {
        try? FileManager.default.removeItem(at: directory())
    }

    static func diskUsage(profileID: UUID?) -> Int {
        let files: [URL]
        if let profileID {
            let url = fileURL(profileID)
            files = ["", "-wal", "-shm", "-journal"].map { URL(fileURLWithPath: url.path + $0) }
        } else {
            files = (try? FileManager.default.contentsOfDirectory(
                at: directory(),
                includingPropertiesForKeys: [.fileSizeKey]
            )) ?? []
        }
        return files.reduce(0) { total, url in
            total + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    // MARK: - Meta

    func meta(_ key: String) async -> String? {
        await read({ db in
            try MirrorSQL.meta(key, in: db)
        }, fallback: nil)
    }

    func setMeta(_ key: String, _ value: String) async {
        _ = await write { db in
            try db.execute(
                sql: "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                arguments: [key, value]
            )
        }
    }

    func isReady() async -> Bool {
        await read({ db in
            try MirrorSQL.isReady(in: db)
        }, fallback: false)
    }

    func isLibrarySynced(_ id: String) async -> Bool {
        await meta("library_synced_\(id)") != nil
    }

    func isFavoritesSynced() async -> Bool {
        await meta("last_favorites_sync") != nil
    }

    /// Builds the deferred secondary indexes once after sync lands.
    func ensureDeferredIndexes() async -> Bool {
        let exists = await read({ db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND name = 'idx_items_grid'"
            ) ?? 0
        }, fallback: 1)
        guard exists == 0 else { return false }
        let result = await writeResult { db -> Bool in
            try db.execute(sql: MirrorSchema.deferredIndexes)
            return true
        }
        if result == true { emit(.items) }
        return result == true
    }

    // MARK: - Views

    func views() async -> [MirrorView] {
        await read({ db in
            try MirrorSQL.views(in: db)
        }, fallback: [])
    }

    func replaceViews(_ views: [MirrorView]) async -> Bool {
        let fts = ftsAvailable
        let result = await writeResult { db -> Bool in
            let changed = try MirrorSQL.views(in: db) != views
            try db.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS incoming_views (id TEXT PRIMARY KEY)")
            try db.execute(sql: "DELETE FROM incoming_views")
            for view in views {
                try db.execute(sql: "INSERT INTO incoming_views (id) VALUES (?)", arguments: [view.id])
                try db.execute(
                    sql: """
                    INSERT INTO views (id, name, collection_type, item_type, sort_index) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET name = excluded.name, collection_type = excluded.collection_type,
                        item_type = excluded.item_type, sort_index = excluded.sort_index
                    """,
                    arguments: [view.id, view.name, view.collectionType, view.itemType, view.sortIndex]
                )
            }
            let revoked = try Row.fetchAll(
                db,
                sql: "SELECT rowid, id, dto FROM items WHERE library_id IS NOT NULL AND library_id NOT IN (SELECT id FROM incoming_views)"
            )
            for row in revoked {
                _ = try MirrorSQL.deleteItemRow(db, row: row, ftsAvailable: fts)
            }
            try db.execute(sql: "DELETE FROM views WHERE id NOT IN (SELECT id FROM incoming_views)")
            try db.execute(sql: "DELETE FROM incoming_views")
            return changed
        }
        if result == true { emit(.views) }
        return result ?? false
    }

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

        let fts = ftsAvailable
        let result = await writeResult { db -> Bool in
            var changed = false
            for record in records {
                if try MirrorSQL.upsert(record, updatedAt: fetchMillis, ftsAvailable: fts, skipUnchanged: true, in: db) {
                    changed = true
                }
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

    private func upsertRanked(_ records: [MirrorItemRecord], column: String, reset: String, fetchStartedAt: Date) async -> Bool {
        let millis = Int64((fetchStartedAt.timeIntervalSince1970 * 1000).rounded(.down))
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > Date() }
        let records = records.filter { record in
            guard let until = pendingLocalWrites[record.id] else { return true }
            return until <= fetchStartedAt
        }
        let fts = ftsAvailable
        let result = await writeResult { db -> Bool in
            try db.execute(sql: reset)
            var changed = db.changesCount > 0
            for (index, record) in records.enumerated() {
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
                if try MirrorSQL.upsert(ranked, updatedAt: millis, ftsAvailable: fts, skipUnchanged: false, in: db) {
                    changed = true
                }
            }
            return changed
        }
        if result == true { emit(.continueWatching) }
        return result != nil
    }

    func maxItemRowID() async -> Int64 {
        await read({ db in
            try Int64.fetchOne(db, sql: "SELECT COALESCE(MAX(rowid), 0) FROM items") ?? 0
        }, fallback: 0)
    }

    /// Deletes items and all rows under them (parent, series, season), returning ids that vanished.
    func removeItems(ids: [String]) async -> [String] {
        guard !ids.isEmpty else { return [] }
        let fts = ftsAvailable
        let result = await writeResult { db -> [String] in
            var toDelete = Set(ids)
            while true {
                let frontier = Array(toDelete)
                var found = Set<String>()
                for column in ["parent_id", "series_id", "season_id"] {
                    for start in stride(from: 0, to: frontier.count, by: 500) {
                        let chunk = Array(frontier[start..<min(start + 500, frontier.count)])
                        let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                        let rows = try String.fetchAll(
                            db,
                            sql: "SELECT id FROM items WHERE \(column) IN (\(marks))",
                            arguments: StatementArguments(chunk)
                        )
                        found.formUnion(rows)
                    }
                }
                if found.isSubset(of: toDelete) { break }
                toDelete.formUnion(found)
            }
            var removed: [String] = []
            for id in toDelete {
                guard let row = try Row.fetchOne(
                    db,
                    sql: "SELECT rowid, id, dto FROM items WHERE id = ?",
                    arguments: [id]
                ) else { continue }
                if try MirrorSQL.deleteItemRow(db, row: row, ftsAvailable: fts) {
                    removed.append(id)
                }
            }
            return removed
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
        let fts = ftsAvailable
        let types = itemTypes ?? []
        let result = await writeResult { db -> Int in
            var bindings: [(any DatabaseValueConvertible)?] = [libraryID]
            var typeClause = ""
            if !types.isEmpty {
                typeClause = " AND item_type IN (\(types.map { _ in "?" }.joined(separator: ", ")))"
                bindings.append(contentsOf: types)
            }
            let local = try Row.fetchAll(
                db,
                sql: "SELECT rowid, id, dto FROM items WHERE library_id = ?" + typeClause,
                arguments: StatementArguments(bindings)
            )
            var removed = 0
            for row in local {
                let rowid: Int64 = row["rowid"]
                let id: String = row["id"]
                if ids.contains(id) || rowid > sinceRowID { continue }
                if try MirrorSQL.deleteItemRow(db, row: row, ftsAvailable: fts) {
                    removed += 1
                }
            }
            return removed
        }
        if let removed = result, removed > 0 { emit(.library(libraryID)) }
        return result != nil
    }

    // MARK: - Cold slice seen ids

    func addSeenIDs(libraryID: String, itemIDs: [String]) async -> Bool {
        guard !itemIDs.isEmpty else { return true }
        return await write { db in
            for id in itemIDs {
                try db.execute(
                    sql: "INSERT OR IGNORE INTO sync_seen (library_id, item_id) VALUES (?, ?)",
                    arguments: [libraryID, id]
                )
            }
        }
    }

    func seenIDs(libraryID: String) async -> Set<String> {
        await read({ db in
            Set(try String.fetchAll(
                db,
                sql: "SELECT item_id FROM sync_seen WHERE library_id = ?",
                arguments: [libraryID]
            ))
        }, fallback: [])
    }

    func clearSeenIDs(libraryID: String) async {
        _ = await write { db in
            try db.execute(sql: "DELETE FROM sync_seen WHERE library_id = ?", arguments: [libraryID])
        }
    }

    func boxSetIDs(libraryID: String) async -> [String] {
        await read({ db in
            try String.fetchAll(
                db,
                sql: "SELECT id FROM items WHERE parent_id = ? AND item_type = 'BoxSet' ORDER BY sort_name COLLATE NOCASE ASC, id ASC",
                arguments: [libraryID]
            )
        }, fallback: [])
    }

    /// Replaces one BoxSet's complete member list in server curation order.
    func setCollectionMembers(collectionID: String, members: [(String, Int)]) async -> Bool {
        let result = await writeResult { db -> Bool in
            let existing = try String.fetchAll(
                db,
                sql: "SELECT item_id || ':' || COALESCE(sort_index, -1) FROM collection_members WHERE collection_id = ? ORDER BY item_id",
                arguments: [collectionID]
            )
            let incoming = members.map { "\($0.0):\($0.1)" }.sorted()
            try db.execute(sql: "DELETE FROM collection_members WHERE collection_id = ?", arguments: [collectionID])
            for (itemID, sortIndex) in members {
                try db.execute(
                    sql: """
                    INSERT INTO collection_members (collection_id, item_id, sort_index) VALUES (?, ?, ?)
                    ON CONFLICT(collection_id, item_id) DO UPDATE SET sort_index = excluded.sort_index
                    """,
                    arguments: [collectionID, itemID, sortIndex]
                )
            }
            try db.execute(
                sql: "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                arguments: ["boxset_synced_\(collectionID)", "1"]
            )
            return existing != incoming
        }
        if result == true { emit(.items) }
        return result != nil
    }

    // MARK: - Local user-data writes

    func markLocalUserData(itemID: String, isFavorite: Bool? = nil, isPlayed: Bool? = nil, playbackPositionTicks: Int? = nil) async {
        let now = Date()
        let millis = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
        let nowInterval = now.timeIntervalSince1970
        pendingLocalWrites[itemID] = now.addingTimeInterval(5)
        let result = await writeResult { db -> Bool in
            var changed = false
            if let isFavorite {
                try db.execute(
                    sql: "UPDATE items SET is_favorite = ?, updated_at = ? WHERE id = ?",
                    arguments: [isFavorite ? 1 : 0, millis, itemID]
                )
                if db.changesCount > 0 { changed = true }
            }
            if let isPlayed {
                try db.execute(
                    sql: """
                    UPDATE items SET played = ?,
                        play_count = CASE WHEN ? = 1 THEN MAX(play_count, 1) ELSE 0 END,
                        last_played_date = CASE WHEN ? = 1 THEN
                            CASE WHEN last_played_date > ? THEN last_played_date ELSE ? END
                            ELSE last_played_date END,
                        updated_at = ? WHERE id = ?
                    """,
                    arguments: [isPlayed ? 1 : 0, isPlayed ? 1 : 0, isPlayed ? 1 : 0, nowInterval, nowInterval, millis, itemID]
                )
                if db.changesCount > 0 { changed = true }
            }
            if let playbackPositionTicks {
                let existing = try Row.fetchOne(
                    db,
                    sql: "SELECT runtime_ticks, played, last_played_date FROM items WHERE id = ?",
                    arguments: [itemID]
                )
                if let existing {
                    let runtimeTicks: Int? = existing["runtime_ticks"]
                    let currentPlayed: Int = existing["played"]
                    let existingLastPlayed: Double? = existing["last_played_date"]
                    let crossedThreshold: Bool = {
                        guard let runtimeTicks, runtimeTicks > 0 else { return false }
                        return Double(playbackPositionTicks) / Double(runtimeTicks) >= 0.9
                    }()
                    let resolvedPlayed: Bool
                    let resolvedPosition: Int
                    if isPlayed == true || crossedThreshold {
                        resolvedPlayed = true
                        resolvedPosition = 0
                    } else {
                        resolvedPlayed = isPlayed ?? (currentPlayed != 0)
                        resolvedPosition = max(playbackPositionTicks, 0)
                    }
                    let lastPlayed = max(existingLastPlayed ?? nowInterval, nowInterval)
                    try db.execute(
                        sql: """
                        UPDATE items SET playback_position_ticks = ?, played = ?, last_played_date = ?, updated_at = ?
                        WHERE id = ?
                        """,
                        arguments: [resolvedPosition, resolvedPlayed ? 1 : 0, lastPlayed, millis, itemID]
                    )
                    if resolvedPlayed != (currentPlayed != 0) { changed = true }
                }
            }
            return changed
        }
        if result == true { emit(.items) }
    }

    /// Makes `is_favorite` match the server's complete favorites list. Rows written at or
    /// after `since` are newer than the snapshot and keep their flag.
    func setFavoriteIDs(_ ids: Set<String>, since: Date) async -> Bool {
        let sinceMillis = Int64((since.timeIntervalSince1970 * 1000).rounded(.down))
        let result = await writeResult { db -> Bool in
            let nowMillis = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
            let current = try String.fetchAll(
                db,
                sql: "SELECT id FROM items WHERE is_favorite = 1 AND updated_at < ?",
                arguments: [sinceMillis]
            )
            var flipped = false
            for id in current where !ids.contains(id) {
                try db.execute(
                    sql: "UPDATE items SET is_favorite = 0, updated_at = ? WHERE id = ?",
                    arguments: [nowMillis, id]
                )
                flipped = true
            }
            for id in ids {
                try db.execute(
                    sql: "UPDATE items SET is_favorite = 1, updated_at = ? WHERE id = ? AND is_favorite = 0 AND updated_at < ?",
                    arguments: [nowMillis, id, sinceMillis]
                )
                if db.changesCount > 0 { flipped = true }
            }
            return flipped
        }
        if result == true { emit(.favorites) }
        return result != nil
    }

    /// Patches user data from a WebSocket `UserDataChanged` message without touching DTO blobs.
    func applyUserData(_ updates: [UserItemDataDto]) async -> [String] {
        guard !updates.isEmpty else { return [] }
        let nowMillis = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
        let result = await writeResult { db -> [String] in
            var touched: [String] = []
            for data in updates {
                let rawID = data.itemID ?? data.key
                guard !rawID.isEmpty else { continue }
                try db.execute(
                    sql: """
                    UPDATE items SET
                        played = COALESCE(?, played),
                        playback_position_ticks = COALESCE(?, playback_position_ticks),
                        play_count = COALESCE(?, play_count),
                        is_favorite = COALESCE(?, is_favorite),
                        unplayed_item_count = COALESCE(?, unplayed_item_count),
                        last_played_date = COALESCE(?, last_played_date),
                        updated_at = ?
                    WHERE id = ?
                    """,
                    arguments: [
                        data.isPlayed.map { $0 ? 1 : 0 },
                        data.playbackPositionTicks,
                        data.playCount,
                        data.isFavorite.map { $0 ? 1 : 0 },
                        data.unplayedItemCount,
                        data.lastPlayedDate?.timeIntervalSince1970,
                        nowMillis,
                        rawID,
                    ]
                )
                if db.changesCount > 0 { touched.append(rawID) }
            }
            return touched
        }
        let touched = result ?? []
        if !touched.isEmpty { emit(.continueWatching) }
        return touched
    }

    /// Guarded watch-state sweep write. Only existing rows older than `since` change, and
    /// only `resume` rows may insert. Returns ids whose user-data columns actually moved.
    func applyUserState(
        dtos: [BaseItemDto],
        resume: [BaseItemDto],
        since: Date,
        skip: Set<String>
    ) async -> [String] {
        let sinceMillis = Int64((since.timeIntervalSince1970 * 1000).rounded(.down))
        let nowMillis = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
        let fts = ftsAvailable
        let result = await writeResult { db -> [String] in
            var before: [String: MirrorUserDataColumns] = [:]
            var accepted: [MirrorItemRecord] = []
            var seen = Set<String>()
            for (list, mayInsert) in [(dtos, false), (resume, true)] {
                for dto in list {
                    guard let id = dto.id, !id.isEmpty, !skip.contains(id), !seen.contains(id) else { continue }
                    let row = try Row.fetchOne(
                        db,
                        sql: "SELECT updated_at, played, playback_position_ticks, play_count, is_favorite, unplayed_item_count, last_played_date FROM items WHERE id = ?",
                        arguments: [id]
                    )
                    if let row {
                        let updated: Int64 = row["updated_at"]
                        if updated >= sinceMillis { continue }
                        before[id] = MirrorUserDataColumns(row: row)
                    } else if !mayInsert {
                        continue
                    }
                    guard let record = MirrorItemRecord(dto: dto) else { continue }
                    accepted.append(record)
                    seen.insert(id)
                }
            }
            var changed: [String] = []
            for record in accepted {
                let wrote = try MirrorSQL.upsert(record, updatedAt: nowMillis, ftsAvailable: fts, skipUnchanged: false, in: db)
                if !wrote { continue }
                let after = try Row.fetchOne(
                    db,
                    sql: "SELECT played, playback_position_ticks, play_count, is_favorite, unplayed_item_count, last_played_date FROM items WHERE id = ?",
                    arguments: [record.id]
                )
                guard let after else { continue }
                let newColumns = MirrorUserDataColumns(row: after)
                if let old = before[record.id] {
                    if old != newColumns { changed.append(record.id) }
                } else {
                    changed.append(record.id)
                }
            }
            return changed
        }
        let changed = result ?? []
        if !changed.isEmpty { emit(.continueWatching) }
        return changed
    }

    func pendingLocalWriteIDs() async -> Set<String> {
        let now = Date()
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > now }
        return Set(pendingLocalWrites.keys)
    }

    func localLeafState() async -> MirrorLocalLeafState {
        await read({ db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT id, played, playback_position_ticks FROM items WHERE item_type IN ('Movie', 'Episode')"
            )
            var played = Set<String>()
            var inProgress = Set<String>()
            var known = Set<String>()
            for row in rows {
                let id: String = row["id"]
                let isPlayed: Int = row["played"]
                let position: Int = row["playback_position_ticks"]
                known.insert(id)
                if isPlayed != 0 {
                    played.insert(id)
                } else if position > 0 {
                    inProgress.insert(id)
                }
            }
            return MirrorLocalLeafState(played: played, inProgress: inProgress, known: known)
        }, fallback: MirrorLocalLeafState(played: [], inProgress: [], known: []))
    }

    func parentIDs(for ids: [String]) async -> [String] {
        guard !ids.isEmpty else { return [] }
        return await read({ db in
            var result = Set<String>()
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let rows = try Row.fetchAll(
                    db,
                    sql: "SELECT series_id, season_id FROM items WHERE id IN (\(marks))",
                    arguments: StatementArguments(chunk)
                )
                for row in rows {
                    let seriesID: String? = row["series_id"]
                    let seasonID: String? = row["season_id"]
                    if let seriesID { result.insert(seriesID) }
                    if let seasonID { result.insert(seasonID) }
                }
            }
            return Array(result)
        }, fallback: [])
    }

    func libraryIDs(for ids: [String]) async -> [String: String] {
        guard !ids.isEmpty else { return [:] }
        return await read({ db in
            var result: [String: String] = [:]
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let rows = try Row.fetchAll(
                    db,
                    sql: "SELECT id, library_id FROM items WHERE id IN (\(marks)) AND library_id IS NOT NULL",
                    arguments: StatementArguments(chunk)
                )
                for row in rows {
                    let id: String = row["id"]
                    let libraryID: String = row["library_id"]
                    result[id] = libraryID
                }
            }
            return result
        }, fallback: [:])
    }

    func hasEpisode(among ids: [String]) async -> Bool {
        guard !ids.isEmpty else { return false }
        return await read({ db in
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let found = try Int.fetchOne(
                    db,
                    sql: "SELECT 1 FROM items WHERE item_type = 'Episode' AND id IN (\(marks)) LIMIT 1",
                    arguments: StatementArguments(chunk)
                )
                if found != nil { return true }
            }
            return false
        }, fallback: false)
    }

    // MARK: - Reads

    func homeSnapshot(continueLimit: Int, hiddenLibraryIDs: Set<String>) async -> MirrorHomeSnapshot? {
        await read({ db in
            guard try MirrorSQL.meta("last_views_sync", in: db) != nil else { return nil }

            let resume = try MirrorSQL.queryItems(
                in: db,
                orderBy: "resume_rank ASC",
                whereClause: "resume_rank IS NOT NULL",
                limit: continueLimit
            )
            let nextUp = try MirrorSQL.queryItems(
                in: db,
                orderBy: "next_up_rank ASC",
                whereClause: "next_up_rank IS NOT NULL",
                limit: continueLimit
            )
            var seen = Set<String>()
            let merged = (resume + nextUp).filter { item in
                guard let id = item.id, !seen.contains(id) else { return false }
                seen.insert(id)
                return true
            }.sorted { lhs, rhs in
                let left = lhs.userData?.lastPlayedDate ?? lhs.dateCreated ?? .distantPast
                let right = rhs.userData?.lastPlayedDate ?? rhs.dateCreated ?? .distantPast
                return left > right
            }
            let continueWatching = Array(merged.prefix(continueLimit))

            var rows: [MirrorLibraryRow] = []
            for view in try MirrorSQL.views(in: db) where view.isSupportedLibrary && !hiddenLibraryIDs.contains(view.id) {
                let synced = try MirrorSQL.meta("library_synced_\(view.id)", in: db) != nil
                let homeReady = try MirrorSQL.meta("library_home_ready_\(view.id)", in: db) != nil
                guard synced || homeReady, let collection = view.collection else { continue }
                let types = MirrorSQL.itemTypes(for: collection)
                let marks = types.map { _ in "?" }.joined(separator: ", ")
                var bindings: [(any DatabaseValueConvertible)?] = [view.id]
                for type in types {
                    bindings.append(type)
                }
                // Fetch one extra so Home can tell when a library has more than one row.
                bindings.append(11)
                let items = try MirrorSQL.queryItemSQL(
                    db,
                    "\(MirrorSQL.itemSelect) WHERE library_id = ? AND item_type IN (\(marks)) ORDER BY date_created DESC, id ASC LIMIT ?",
                    StatementArguments(bindings)
                )
                if !items.isEmpty {
                    rows.append(MirrorLibraryRow(view: view, items: items))
                }
            }
            return MirrorHomeSnapshot(continueWatching: continueWatching, libraryRows: rows)
        }, fallback: nil)
    }

    func libraryPage(_ query: MirrorLibraryPageQuery) async -> MirrorLibraryPage? {
        var conditions: [String] = []
        var bindings: [(any DatabaseValueConvertible)?] = []
        var tvShowsInProgress = false

        switch query.scope {
        case .library(let id, let collectionType):
            guard let collectionType, let collection = CollectionType(rawValue: collectionType) else { return nil }
            guard await meta("library_synced_\(id)") != nil else { return nil }
            conditions.append("library_id = ?")
            bindings.append(id)
            let types = MirrorSQL.itemTypes(for: collection)
            guard !types.isEmpty else { return nil }
            conditions.append("item_type IN (\(types.map { _ in "?" }.joined(separator: ", ")))")
            for type in types {
                bindings.append(type)
            }
            if collection == .tvshows && query.watchFilter == .inProgress {
                let detailSynced = await meta("library_detail_synced_\(id)") != nil
                let alreadyWarm = await meta("last_full_sync") != nil
                guard detailSynced || alreadyWarm else { return nil }
                tvShowsInProgress = true
            }
        case .favorites(let type):
            guard await meta("last_favorites_sync") != nil else { return nil }
            conditions.append("is_favorite = 1")
            conditions.append("item_type = ?")
            bindings.append(type)
        }

        switch query.watchFilter {
        case .all:
            break
        case .unwatched:
            conditions.append("played = 0")
        case .watched:
            conditions.append("played = 1")
        case .inProgress:
            if tvShowsInProgress {
                conditions.append("EXISTS (SELECT 1 FROM items ep WHERE ep.series_id = items.id AND ep.item_type = 'Episode' AND ep.played = 0 AND ep.playback_position_ticks > 0)")
            } else {
                conditions.append("played = 0 AND playback_position_ticks > 0")
            }
        }

        if let locationTypes = query.locationTypes {
            guard locationTypes.allSatisfy({ $0 == LocationType.fileSystem.rawValue }) else { return nil }
            conditions.append("location_type = ?")
            bindings.append(LocationType.fileSystem.rawValue)
        }

        if let cursorSortName = query.cursorSortName, let cursorID = query.cursorID {
            conditions.append("(sort_name COLLATE NOCASE > ? COLLATE NOCASE OR (sort_name = ? COLLATE NOCASE AND id > ?))")
            bindings.append(cursorSortName)
            bindings.append(cursorSortName)
            bindings.append(cursorID)
        }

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

    func favorites(type: String, limit: Int) async -> [BaseItemDto]? {
        guard await meta("last_favorites_sync") != nil else { return nil }
        return await queryItemSQL(
            "\(MirrorSQL.itemSelect) WHERE is_favorite = 1 AND item_type = ? ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?",
            [type, limit]
        )
    }

    func search(term: String, limit: Int) async -> [BaseItemDto]? {
        guard await isReady() else { return nil }
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if ftsAvailable {
            let terms = trimmed.split(whereSeparator: \.isWhitespace).map { term in
                let escaped = term.replacingOccurrences(of: "\"", with: "\"\"")
                return "\"\(escaped)\"*"
            }
            guard !terms.isEmpty else { return [] }
            let match = terms.joined(separator: " ")
            let sql = """
            \(MirrorSQL.itemSelect)
            JOIN items_fts ON items_fts.rowid = items.rowid
            WHERE items_fts MATCH ? AND items.item_type IN ('Movie', 'Series')
            ORDER BY rank LIMIT ?
            """
            return await queryItemSQL(sql, [match, limit])
        }

        let pattern = "%\(trimmed)%"
        return await queryItemSQL(
            """
            \(MirrorSQL.itemSelect)
            WHERE item_type IN ('Movie', 'Series')
              AND (name LIKE ? COLLATE NOCASE OR COALESCE(series_name, '') LIKE ? COLLATE NOCASE)
            ORDER BY name COLLATE NOCASE ASC LIMIT ?
            """,
            [pattern, pattern, limit]
        )
    }

    func item(id: String) async -> BaseItemDto? {
        let items = await queryItemSQL("\(MirrorSQL.itemSelect) WHERE id = ? LIMIT 1", [id])
        return items.first
    }

    func seasons(seriesID: String) async -> [BaseItemDto]? {
        await read({ db in
            let items = try MirrorSQL.queryItemSQL(
                db,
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
        await read({ db in
            let season = try Row.fetchOne(
                db,
                sql: "SELECT series_id, index_number FROM items WHERE id = ? AND item_type = 'Season'",
                arguments: [seasonID]
            )
            let storedSeries: String? = season?["series_id"]
            let resolvedSeries = storedSeries ?? seriesID
            let seasonIndex: Int? = season?["index_number"]
            let items: [BaseItemDto]
            if let seasonIndex {
                items = try MirrorSQL.queryItemSQL(
                    db,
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
                    db,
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
        await read({ db in
            let ranked = try MirrorSQL.queryItemSQL(
                db,
                "\(MirrorSQL.itemSelect) WHERE item_type = 'Episode' AND series_id = ? AND next_up_rank IS NOT NULL ORDER BY next_up_rank ASC, id ASC LIMIT 1",
                [seriesID]
            )
            if let first = ranked.first { return first }
            return try MirrorSQL.queryItemSQL(
                db,
                "\(MirrorSQL.itemSelect) WHERE item_type = 'Episode' AND series_id = ? ORDER BY parent_index_number ASC, index_number ASC, id ASC LIMIT 1",
                [seriesID]
            ).first
        }, fallback: nil)
    }

    func boxSetItems(boxSetID: String, offset: Int, limit: Int) async -> MirrorLibraryPage? {
        await read({ db in
            guard try MirrorSQL.meta("boxset_synced_\(boxSetID)", in: db) != nil else { return nil }
            let ids = try String.fetchAll(
                db,
                sql: "SELECT item_id FROM collection_members WHERE collection_id = ? ORDER BY sort_index ASC, item_id ASC LIMIT ? OFFSET ?",
                arguments: [boxSetID, limit + 1, offset]
            )
            let hasMore = ids.count > limit
            let pageIDs = Array(ids.prefix(limit))
            guard !pageIDs.isEmpty else {
                return MirrorLibraryPage(items: [], hasMore: false, totalCount: nil)
            }
            let marks = pageIDs.map { _ in "?" }.joined(separator: ", ")
            let items = try MirrorSQL.queryItemSQL(
                db,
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
        return await read({ db in
            try Int.fetchOne(
                db,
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
        return await read({ db in
            try Double.fetchOne(
                db,
                sql: "SELECT MAX(date_created) FROM items WHERE library_id = ? AND item_type IN (\(marks))",
                arguments: arguments
            )
        }, fallback: nil)
    }

    private func queryItemSQL(_ sql: String, _ arguments: StatementArguments = []) async -> [BaseItemDto] {
        await read({ db in
            try MirrorSQL.queryItemSQL(db, sql, arguments)
        }, fallback: [])
    }
}

private nonisolated enum MirrorSQL {
    static let itemSelect = """
    SELECT items.dto, items.id, items.played, items.playback_position_ticks, items.play_count,
           items.is_favorite, items.unplayed_item_count, items.last_played_date
    FROM items
    """

    static let upsertSQL = """
    INSERT INTO items (
        id, parent_id, library_id, series_id, season_id, item_type, name, sort_name,
        index_number, parent_index_number, production_year, premiere_date, runtime_ticks,
        date_created, played, playback_position_ticks, play_count, is_favorite,
        unplayed_item_count, primary_tag, backdrop_tag, thumb_tag, logo_tag,
        series_primary_tag, parent_backdrop_item_id, parent_backdrop_tag,
        parent_thumb_item_id, parent_thumb_tag, overview, is_virtual, series_name,
        series_status, location_type, path, last_played_date, resume_rank, next_up_rank,
        dto, updated_at
    ) VALUES (
        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
    )
    ON CONFLICT(id) DO UPDATE SET
        parent_id = CASE
            WHEN EXISTS (SELECT 1 FROM views v WHERE v.id = excluded.parent_id) THEN excluded.parent_id
            WHEN EXISTS (SELECT 1 FROM views v WHERE v.id = items.parent_id) THEN items.parent_id
            ELSE excluded.parent_id END,
        library_id = COALESCE(excluded.library_id, items.library_id),
        series_id = COALESCE(excluded.series_id, items.series_id),
        season_id = COALESCE(excluded.season_id, items.season_id),
        item_type = excluded.item_type,
        name = excluded.name,
        sort_name = excluded.sort_name,
        index_number = excluded.index_number,
        parent_index_number = excluded.parent_index_number,
        production_year = excluded.production_year,
        premiere_date = excluded.premiere_date,
        runtime_ticks = excluded.runtime_ticks,
        date_created = excluded.date_created,
        played = excluded.played,
        playback_position_ticks = excluded.playback_position_ticks,
        play_count = excluded.play_count,
        is_favorite = excluded.is_favorite,
        unplayed_item_count = excluded.unplayed_item_count,
        primary_tag = excluded.primary_tag,
        backdrop_tag = excluded.backdrop_tag,
        thumb_tag = excluded.thumb_tag,
        logo_tag = excluded.logo_tag,
        series_primary_tag = excluded.series_primary_tag,
        parent_backdrop_item_id = excluded.parent_backdrop_item_id,
        parent_backdrop_tag = excluded.parent_backdrop_tag,
        parent_thumb_item_id = excluded.parent_thumb_item_id,
        parent_thumb_tag = excluded.parent_thumb_tag,
        overview = excluded.overview,
        is_virtual = excluded.is_virtual,
        series_name = excluded.series_name,
        series_status = excluded.series_status,
        location_type = excluded.location_type,
        path = excluded.path,
        last_played_date = excluded.last_played_date,
        resume_rank = COALESCE(excluded.resume_rank, items.resume_rank),
        next_up_rank = COALESCE(excluded.next_up_rank, items.next_up_rank),
        dto = excluded.dto,
        updated_at = excluded.updated_at
    WHERE excluded.updated_at >= items.updated_at
    RETURNING rowid
    """

    static func meta(_ key: String, in db: Database) throws -> String? {
        try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = ?", arguments: [key])
    }

    static func isReady(in db: Database) throws -> Bool {
        guard try meta("last_views_sync", in: db) != nil else { return false }
        return try Int.fetchOne(db, sql: "SELECT 1 FROM items LIMIT 1") != nil
    }

    static func views(in db: Database) throws -> [MirrorView] {
        try MirrorView.fetchAll(
            db,
            sql: "SELECT id, name, collection_type, item_type, sort_index FROM views ORDER BY sort_index ASC, name COLLATE NOCASE ASC"
        )
    }

    static func queryItems(in db: Database, orderBy: String, whereClause: String, limit: Int) throws -> [BaseItemDto] {
        try queryItemSQL(db, "\(itemSelect) WHERE \(whereClause) ORDER BY \(orderBy) LIMIT ?", [limit])
    }

    static func queryItemSQL(_ db: Database, _ sql: String, _ arguments: StatementArguments = []) throws -> [BaseItemDto] {
        try Row.fetchAll(db, sql: sql, arguments: arguments).compactMap(MirrorRows.item)
    }

    static func itemTypes(for collection: CollectionType) -> [String] {
        switch collection {
        case .movies: [BaseItemKind.movie.rawValue]
        case .tvshows: [BaseItemKind.series.rawValue]
        case .boxsets: [BaseItemKind.boxSet.rawValue]
        default: []
        }
    }

    static func upsert(
        _ record: MirrorItemRecord,
        updatedAt: Int64,
        ftsAvailable: Bool,
        skipUnchanged: Bool,
        in db: Database
    ) throws -> Bool {
        let old = try Row.fetchOne(
            db,
            sql: "SELECT rowid, dto, library_id, parent_id FROM items WHERE id = ?",
            arguments: [record.id]
        )
        let oldRowID: Int64? = old?["rowid"]
        let oldDTO: Data? = old?["dto"]
        let oldLibraryID: String? = old?["library_id"]
        let oldParentID: String? = old?["parent_id"]
        if skipUnchanged, let oldDTO {
            let libraryUnchanged = record.libraryID == nil || record.libraryID == oldLibraryID
            let parentUnchanged = record.parentID == oldParentID
            if oldDTO == record.dto && libraryUnchanged && parentUnchanged {
                return false
            }
        }

        guard let rowid = try Int64.fetchOne(
            db,
            sql: upsertSQL,
            arguments: StatementArguments(bindings(record, updatedAt: updatedAt))
        ) else { return false }

        guard ftsAvailable else { return true }
        if let oldRowID, let oldDTO, let oldItem = try? MirrorJSON.decode(oldDTO) {
            try deleteFTS(db, rowid: oldRowID, item: oldItem)
        }
        try insertFTS(db, rowid: rowid, record: record)
        return true
    }

    static func insertFTS(_ db: Database, rowid: Int64, record: MirrorItemRecord) throws {
        try db.execute(
            sql: "INSERT INTO items_fts (rowid, name, original_title, series_name) VALUES (?, ?, ?, ?)",
            arguments: [rowid, record.name, record.originalTitle ?? "", record.seriesName ?? ""]
        )
    }

    static func deleteFTS(_ db: Database, rowid: Int64, item: BaseItemDto) throws {
        try db.execute(
            sql: """
            INSERT INTO items_fts (items_fts, rowid, name, original_title, series_name)
            VALUES ('delete', ?, ?, ?, ?)
            """,
            arguments: [rowid, item.name ?? "", item.originalTitle ?? "", item.seriesName ?? ""]
        )
    }

    static func deleteItemRow(_ db: Database, row row: Row, ftsAvailable: Bool) throws -> Bool {
        let rowid: Int64 = row["rowid"]
        let id: String = row["id"]
        let dto: Data = row["dto"]
        if ftsAvailable, let oldItem = try? MirrorJSON.decode(dto) {
            try deleteFTS(db, rowid: rowid, item: oldItem)
        }
        try db.execute(sql: "DELETE FROM items WHERE id = ?", arguments: [id])
        let deleted = db.changesCount > 0
        try db.execute(
            sql: "DELETE FROM collection_members WHERE collection_id = ? OR item_id = ?",
            arguments: [id, id]
        )
        return deleted
    }

    static func bindings(_ record: MirrorItemRecord, updatedAt: Int64) -> [(any DatabaseValueConvertible)?] {
        [
            record.id,
            record.parentID,
            record.libraryID,
            record.seriesID,
            record.seasonID,
            record.itemType,
            record.name,
            record.sortName,
            record.indexNumber,
            record.parentIndexNumber,
            record.productionYear,
            record.premiereDate,
            record.runtimeTicks,
            record.dateCreated,
            record.played ? 1 : 0,
            record.playbackPositionTicks,
            record.playCount,
            record.isFavorite ? 1 : 0,
            record.unplayedItemCount,
            record.primaryTag,
            record.backdropTag,
            record.thumbTag,
            record.logoTag,
            record.seriesPrimaryTag,
            record.parentBackdropItemID,
            record.parentBackdropTag,
            record.parentThumbItemID,
            record.parentThumbTag,
            record.overview,
            record.isVirtual ? 1 : 0,
            record.seriesName,
            record.seriesStatus,
            record.locationType,
            record.path,
            record.lastPlayedDate,
            record.resumeRank,
            record.nextUpRank,
            record.dto,
            updatedAt,
        ]
    }
}

private nonisolated enum MirrorRows {
    static func item(_ row: Row) -> BaseItemDto? {
        let data: Data = row["dto"]
        guard var item = try? MirrorJSON.decode(data) else { return nil }
        let rowID: String? = row["id"]
        let id = rowID ?? item.id ?? ""
        var userData = item.userData ?? UserItemDataDto(key: id)
        let played: Int = row["played"]
        let playbackPositionTicks: Int = row["playback_position_ticks"]
        let playCount: Int = row["play_count"]
        let isFavorite: Int = row["is_favorite"]
        let unplayedItemCount: Int? = row["unplayed_item_count"]
        let lastPlayedDate: Double? = row["last_played_date"]
        userData.itemID = id
        userData.isPlayed = played != 0
        userData.playbackPositionTicks = playbackPositionTicks
        userData.playCount = playCount
        userData.isFavorite = isFavorite != 0
        userData.unplayedItemCount = unplayedItemCount
        userData.lastPlayedDate = lastPlayedDate.map(Date.init(timeIntervalSince1970:))
        item.userData = userData
        return item
    }
}

private extension MirrorItemRecord {
    /// Copy of a record with new rank values, without re-encoding the DTO.
    nonisolated init(dtoRecord: MirrorItemRecord, resumeRank: Int?, nextUpRank: Int?) {
        id = dtoRecord.id
        dto = dtoRecord.dto
        parentID = dtoRecord.parentID
        libraryID = dtoRecord.libraryID
        seriesID = dtoRecord.seriesID
        seasonID = dtoRecord.seasonID
        itemType = dtoRecord.itemType
        name = dtoRecord.name
        originalTitle = dtoRecord.originalTitle
        sortName = dtoRecord.sortName
        indexNumber = dtoRecord.indexNumber
        parentIndexNumber = dtoRecord.parentIndexNumber
        productionYear = dtoRecord.productionYear
        premiereDate = dtoRecord.premiereDate
        runtimeTicks = dtoRecord.runtimeTicks
        dateCreated = dtoRecord.dateCreated
        played = dtoRecord.played
        playbackPositionTicks = dtoRecord.playbackPositionTicks
        playCount = dtoRecord.playCount
        isFavorite = dtoRecord.isFavorite
        unplayedItemCount = dtoRecord.unplayedItemCount
        primaryTag = dtoRecord.primaryTag
        backdropTag = dtoRecord.backdropTag
        thumbTag = dtoRecord.thumbTag
        logoTag = dtoRecord.logoTag
        seriesPrimaryTag = dtoRecord.seriesPrimaryTag
        parentBackdropItemID = dtoRecord.parentBackdropItemID
        parentBackdropTag = dtoRecord.parentBackdropTag
        parentThumbItemID = dtoRecord.parentThumbItemID
        parentThumbTag = dtoRecord.parentThumbTag
        overview = dtoRecord.overview
        isVirtual = dtoRecord.isVirtual
        seriesName = dtoRecord.seriesName
        seriesStatus = dtoRecord.seriesStatus
        locationType = dtoRecord.locationType
        path = dtoRecord.path
        lastPlayedDate = dtoRecord.lastPlayedDate
        self.resumeRank = resumeRank
        self.nextUpRank = nextUpRank
    }
}
