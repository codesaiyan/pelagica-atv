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

actor MirrorDatabase {
    let pool: DatabasePool
    private let profileID: UUID
    var pendingLocalWrites: [String: Date] = [:]
    var changeContinuation: AsyncStream<MirrorChange.Kind>.Continuation?
    private var inFlightCalls = 0
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    init(profileID: UUID) throws {
        let url = Self.fileURL(profileID)
        self.profileID = profileID
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        do {
            pool = try Self.open(url: url, profileID: profileID)
        } catch {
            Self.removeFiles(profileID: profileID)
            pool = try Self.open(url: url, profileID: profileID)
        }
    }

    static func open(url: URL, profileID: UUID) throws -> DatabasePool {
        let path = url.path

        if FileManager.default.fileExists(atPath: path) {
            var probeConfig = Configuration()
            probeConfig.readonly = true
            let version: String? = try? DatabaseQueue(path: path, configuration: probeConfig).read { database in
                try String.fetchOne(database, sql: "SELECT value FROM meta WHERE key = 'schema_version'")
            }
            if version != String(MirrorSchema.version) {
                Self.removeFiles(profileID: profileID)
            }
        }

        var config = Configuration()
        config.maximumReaderCount = 4
        config.busyMode = .timeout(2)
        config.prepareDatabase { database in
            try database.execute(sql: "PRAGMA temp_store = MEMORY")
            try database.execute(sql: "PRAGMA cache_size = \(MirrorSchema.cacheSizeKiB)")
            try database.execute(sql: "PRAGMA synchronous = NORMAL")
            try database.execute(sql: "PRAGMA journal_size_limit = \(MirrorSchema.journalSizeLimit)")
            try database.execute(sql: "PRAGMA mmap_size = \(MirrorSchema.mmapSize)")
        }

        let pool = try DatabasePool(path: path, configuration: config)
        do {
            try pool.write { database in
                try database.execute(sql: MirrorSchema.tables)
                // Search is server-only now; drop the old FTS table without a resync.
                try database.execute(sql: "DROP TABLE IF EXISTS items_fts")
                try database.execute(
                    sql: """
                        INSERT INTO meta (key, value) VALUES ('schema_version', ?)
                        ON CONFLICT(key) DO UPDATE SET value = excluded.value
                        """,
                    arguments: [String(MirrorSchema.version)]
                )
            }
        } catch {
            throw MirrorDatabaseError.openFailed(String(describing: error))
        }

        Self.hardenPermissions(url: url)
        return pool
    }

    /// Mirrors Jellybeam: owner-only permissions on the db and its sidecar files.
    static func hardenPermissions(url: URL) {
        for suffix in ["", "-wal", "-shm", "-journal"] {
            let path = url.path + suffix
            if FileManager.default.fileExists(atPath: path) {
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            }
        }
    }

    // MARK: - Access

    private func beginCall() {
        inFlightCalls += 1
    }

    private func endCall() {
        inFlightCalls -= 1
        guard inFlightCalls == 0 else { return }
        let waiters = idleWaiters
        idleWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// Waits for every read, write and maintenance call that already started.
    func waitUntilIdle() async {
        guard inFlightCalls > 0 else { return }
        await withCheckedContinuation { continuation in
            idleWaiters.append(continuation)
        }
    }

    func read<T: Sendable>(
        _ body: @escaping @Sendable (Database) throws -> T,
        fallback: T
    ) async -> T {
        beginCall()
        defer { endCall() }
        do {
            return try await pool.read(body)
        } catch {
            MirrorLog.error(error)
            return fallback
        }
    }

    /// Runs one write transaction. GRDB commits on success and rolls back on error.
    func write(_ body: @escaping @Sendable (Database) throws -> Void) async -> Bool {
        beginCall()
        defer { endCall() }
        do {
            try await pool.write(body)
            return true
        } catch {
            MirrorLog.error(error)
            return false
        }
    }

    /// Runs one write transaction and returns its result, or nil on failure.
    func writeResult<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async -> T? {
        beginCall()
        defer { endCall() }
        do {
            return try await pool.write(body)
        } catch {
            MirrorLog.error(error)
            return nil
        }
    }

    /// Runs after sync and before file removal. Outside a transaction, so the
    /// passive checkpoint can run; optimize refreshes planner statistics.
    func runMaintenance() async {
        beginCall()
        defer { endCall() }
        do {
            try await pool.writeWithoutTransaction { database in
                _ = try Row.fetchAll(database, sql: "PRAGMA wal_checkpoint(PASSIVE)")
                try database.execute(sql: "PRAGMA optimize")
            }
        } catch {
            MirrorLog.error(error)
        }
    }

    /// Bounds WAL growth between cold slices. Runs outside a write transaction.
    func checkpointIfWALExceedsLimit(
        threshold: Int64 = Int64(MirrorSchema.walCheckpointThreshold)
    ) async -> Bool {
        beginCall()
        defer { endCall() }
        let walPath = Self.fileURL(profileID).path + "-wal"
        let attributes = try? FileManager.default.attributesOfItem(atPath: walPath)
        let walSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        guard walSize >= threshold else { return false }
        do {
            try await pool.writeWithoutTransaction { database in
                _ = try Row.fetchAll(database, sql: "PRAGMA wal_checkpoint(PASSIVE)")
            }
            return true
        } catch {
            MirrorLog.error(error)
            return false
        }
    }

    // MARK: - Changes

    /// Commit-ordered change feed from the writer, like Jellybeam's broadcast feed.
    func changes() -> AsyncStream<MirrorChange.Kind> {
        changeContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(
            of: MirrorChange.Kind.self,
            bufferingPolicy: .bufferingNewest(64)
        )
        changeContinuation = continuation
        return stream
    }

    func emit(_ kind: MirrorChange.Kind) {
        changeContinuation?.yield(kind)
    }

    // MARK: - Files

    static func directory() -> URL {
        URL.cachesDirectory.appending(path: "PelagicaMirror", directoryHint: .isDirectory)
    }

    static func fileURL(_ profileID: UUID) -> URL {
        directory().appending(path: "\(profileID.uuidString).sqlite")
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

}

extension MirrorDatabase {

    // MARK: - Meta

    func meta(_ key: String) async -> String? {
        await read({ database in
            try MirrorSQL.meta(key, in: database)
        }, fallback: nil)
    }

    func setMeta(_ key: String, _ value: String) async {
        _ = await write { database in
            try database.execute(
                sql: """
                    INSERT INTO meta (key, value) VALUES (?, ?)
                    ON CONFLICT(key) DO UPDATE SET value = excluded.value
                    WHERE meta.value IS NOT excluded.value
                    """,
                arguments: [key, value]
            )
        }
    }

    func clearMeta(_ key: String) async {
        _ = await write { database in
            try database.execute(sql: "DELETE FROM meta WHERE key = ?", arguments: [key])
        }
    }

    func isReady() async -> Bool {
        await read({ database in
            try MirrorSQL.isReady(in: database)
        }, fallback: false)
    }

    func isLibrarySynced(_ id: String) async -> Bool {
        await meta("library_synced_\(id)") != nil
    }

    func isFavoritesSynced() async -> Bool {
        await meta("last_favorites_sync") != nil
    }

    /// Builds every missing deferred secondary index after sync lands.
    func ensureDeferredIndexes() async -> Bool {
        let expected = MirrorSchema.deferredIndexNames
        let marks = expected.map { _ in "?" }.joined(separator: ", ")
        let exists = await read({ database in
            try Int.fetchOne(
                database,
                sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND name IN (\(marks))",
                arguments: StatementArguments(expected)
            ) ?? 0
        }, fallback: expected.count)
        guard exists < expected.count else { return false }
        let result = await writeResult { database -> Bool in
            try database.execute(sql: MirrorSchema.deferredIndexes)
            return true
        }
        if result == true { emit(.items) }
        return result == true
    }

    // MARK: - Views

    func views() async -> [MirrorView] {
        await read({ database in
            try MirrorSQL.views(in: database)
        }, fallback: [])
    }

    func replaceViews(_ views: [MirrorView]) async -> Bool {
        let result = await writeResult { database -> Bool in
            let previous = try MirrorSQL.views(in: database)
            let changed = previous != views
            guard changed else { return false }
            let incomingIDs = Set(views.map(\.id))
            let removedIDs = previous.map(\.id).filter { !incomingIDs.contains($0) }
            let previousByID = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
            try database.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS incoming_views (id TEXT PRIMARY KEY)")
            try database.execute(sql: "DELETE FROM incoming_views")
            for view in views {
                try database.execute(sql: "INSERT INTO incoming_views (id) VALUES (?)", arguments: [view.id])
                guard previousByID[view.id] != view else { continue }
                try database.execute(
                    sql: """
                    INSERT INTO views (id, name, collection_type, item_type, sort_index) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET name = excluded.name, collection_type = excluded.collection_type,
                        item_type = excluded.item_type, sort_index = excluded.sort_index
                    """,
                    arguments: [view.id, view.name, view.collectionType, view.itemType, view.sortIndex]
                )
            }
            try MirrorSQL.deleteRevokedItems(in: database)
            for id in removedIDs {
                for key in ["library_synced_", "library_detail_synced_", "library_home_ready_"] {
                    try database.execute(sql: "DELETE FROM meta WHERE key = ?", arguments: [key + id])
                }
                try database.execute(
                    sql: "DELETE FROM meta WHERE key LIKE ? OR key LIKE ?",
                    arguments: ["sync_cursor_\(id)_%", "sync_since_rowid_\(id)_%"]
                )
                try database.execute(sql: "DELETE FROM sync_seen WHERE library_id = ?", arguments: [id])
            }
            try database.execute(sql: "DELETE FROM views WHERE id NOT IN (SELECT id FROM incoming_views)")
            try database.execute(sql: "DELETE FROM incoming_views")
            return changed
        }
        if result == true { emit(.views) }
        return result ?? false
    }

}
