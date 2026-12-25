//
//  MirrorDatabase+UserData.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

struct LocalUserDataUpdate: Sendable {
    let itemID: String
    let isFavorite: Bool?
    let isPlayed: Bool?
    let playbackPositionTicks: Int?
    let millis: Int64
    let nowInterval: TimeInterval
}

nonisolated func applyLocalUserData(_ update: LocalUserDataUpdate, in database: Database) throws -> Bool {
    var changed = false
    if let isFavorite = update.isFavorite, try applyFavorite(isFavorite, update: update, in: database) {
        changed = true
    }
    if let isPlayed = update.isPlayed, try applyPlayed(isPlayed, update: update, in: database) {
        changed = true
    }
    if let ticks = update.playbackPositionTicks, try applyPlaybackPosition(ticks, update: update, in: database) {
        changed = true
    }
    return changed
}

nonisolated func applyFavorite(_ isFavorite: Bool, update: LocalUserDataUpdate, in database: Database) throws -> Bool {
    try database.execute(
        sql: "UPDATE items SET is_favorite = ?, updated_at = ? WHERE id = ?",
        arguments: [isFavorite ? 1 : 0, update.millis, update.itemID]
    )
    return database.changesCount > 0
}

nonisolated func applyPlayed(_ isPlayed: Bool, update: LocalUserDataUpdate, in database: Database) throws -> Bool {
    try database.execute(
        sql: """
        UPDATE items SET played = ?,
            play_count = CASE WHEN ? = 1 THEN MAX(play_count, 1) ELSE 0 END,
            last_played_date = CASE WHEN ? = 1 THEN
                CASE WHEN last_played_date > ? THEN last_played_date ELSE ? END
                ELSE last_played_date END,
            updated_at = ? WHERE id = ?
        """,
        arguments: [
            isPlayed ? 1 : 0, isPlayed ? 1 : 0, isPlayed ? 1 : 0,
            update.nowInterval, update.nowInterval, update.millis, update.itemID
        ]
    )
    return database.changesCount > 0
}

nonisolated func applyPlaybackPosition(
    _ ticks: Int,
    update: LocalUserDataUpdate,
    in database: Database
) throws -> Bool {
    let existing = try Row.fetchOne(
        database,
        sql: "SELECT runtime_ticks, played, last_played_date FROM items WHERE id = ?",
        arguments: [update.itemID]
    )
    guard let existing else { return false }
    let runtimeTicks: Int? = existing["runtime_ticks"]
    let currentPlayed: Int = existing["played"]
    let existingLastPlayed: Double? = existing["last_played_date"]
    let crossedThreshold: Bool = {
        guard let runtimeTicks, runtimeTicks > 0 else { return false }
        return Double(ticks) / Double(runtimeTicks) >= 0.9
    }()
    let resolvedPlayed: Bool
    let resolvedPosition: Int
    if update.isPlayed == true || crossedThreshold {
        resolvedPlayed = true
        resolvedPosition = 0
    } else {
        resolvedPlayed = update.isPlayed ?? (currentPlayed != 0)
        resolvedPosition = max(ticks, 0)
    }
    let lastPlayed = max(existingLastPlayed ?? update.nowInterval, update.nowInterval)
    try database.execute(
        sql: """
        UPDATE items SET playback_position_ticks = ?, played = ?, last_played_date = ?, updated_at = ?
        WHERE id = ?
        """,
        arguments: [resolvedPosition, resolvedPlayed ? 1 : 0, lastPlayed, update.millis, update.itemID]
    )
    return resolvedPlayed != (currentPlayed != 0)
}

nonisolated func writeUserStateChanges(_ request: UserStateWriteRequest, in database: Database) throws -> [String] {
    let accepted = try acceptedUserStateRecords(request, in: database)
    return try writeAcceptedUserState(accepted, nowMillis: request.nowMillis, in: database)
}

extension MirrorDatabase {

    // MARK: - Local user-data writes

    func markLocalUserData(
        itemID: String,
        isFavorite: Bool? = nil,
        isPlayed: Bool? = nil,
        playbackPositionTicks: Int? = nil
    ) async {
        let now = Date()
        let millis = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
        let nowInterval = now.timeIntervalSince1970
        pendingLocalWrites[itemID] = now.addingTimeInterval(5)
        let update = LocalUserDataUpdate(
            itemID: itemID,
            isFavorite: isFavorite,
            isPlayed: isPlayed,
            playbackPositionTicks: playbackPositionTicks,
            millis: millis,
            nowInterval: nowInterval
        )
        let result = await writeResult { database -> Bool in
            try applyLocalUserData(update, in: database)
        }
        if result == true { emit(.items) }
    }

    /// Makes `is_favorite` match the server's complete favorites list. Rows written at or
    /// after `since` are newer than the snapshot and keep their flag.
    func setFavoriteIDs(_ ids: Set<String>, since: Date) async -> Bool {
        let sinceMillis = Int64((since.timeIntervalSince1970 * 1000).rounded(.down))
        let result = await writeResult { database -> Bool in
            let nowMillis = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
            try MirrorSQL.replaceTempIDs(ids, in: "favorite_ids", database: database)
            try database.execute(
                sql: """
                    UPDATE items SET is_favorite = 0, updated_at = ?
                    WHERE is_favorite = 1 AND updated_at < ?
                      AND id NOT IN (SELECT id FROM favorite_ids)
                    """,
                arguments: [nowMillis, sinceMillis]
            )
            var flipped = database.changesCount > 0
            try database.execute(
                sql: """
                    UPDATE items SET is_favorite = 1, updated_at = ?
                    WHERE is_favorite = 0 AND updated_at < ?
                      AND id IN (SELECT id FROM favorite_ids)
                    """,
                arguments: [nowMillis, sinceMillis]
            )
            if database.changesCount > 0 { flipped = true }
            try database.execute(sql: "DELETE FROM favorite_ids")
            return flipped
        }
        if result == true { emit(.favorites) }
        return result != nil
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
        let request = UserStateWriteRequest(
            dtos: dtos,
            resume: resume,
            sinceMillis: sinceMillis,
            nowMillis: nowMillis,
            skip: skip
        )
        let result = await writeResult { database -> [String] in
            try writeUserStateChanges(request, in: database)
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
        await read({ database in
            let rows = try Row.fetchCursor(
                database,
                sql: """
                    SELECT id, played, playback_position_ticks, last_played_date
                    FROM items WHERE item_type IN ('Movie', 'Episode')
                    """
            )
            var played = Set<String>()
            var inProgress = Set<String>()
            var known = Set<String>()
            var latestPlayed: TimeInterval?
            while let row = try rows.next() {
                let id: String = row["id"]
                let isPlayed: Int = row["played"]
                let position: Int = row["playback_position_ticks"]
                let lastPlayed: Double? = row["last_played_date"]
                known.insert(id)
                if isPlayed != 0 {
                    played.insert(id)
                    if let lastPlayed {
                        latestPlayed = max(latestPlayed ?? lastPlayed, lastPlayed)
                    }
                } else if position > 0 {
                    inProgress.insert(id)
                }
            }
            return MirrorLocalLeafState(
                played: played,
                inProgress: inProgress,
                known: known,
                latestPlayed: latestPlayed
            )
        }, fallback: MirrorLocalLeafState(played: [], inProgress: [], known: [], latestPlayed: nil))
    }

    func parentIDs(for ids: [String]) async -> [String] {
        guard !ids.isEmpty else { return [] }
        return await read({ database in
            var result = Set<String>()
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let rows = try Row.fetchAll(
                    database,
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
        return await read({ database in
            var result: [String: String] = [:]
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let rows = try Row.fetchAll(
                    database,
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
        return await read({ database in
            for start in stride(from: 0, to: ids.count, by: 500) {
                let chunk = Array(ids[start..<min(start + 500, ids.count)])
                let marks = chunk.map { _ in "?" }.joined(separator: ", ")
                let found = try Int.fetchOne(
                    database,
                    sql: "SELECT 1 FROM items WHERE item_type = 'Episode' AND id IN (\(marks)) LIMIT 1",
                    arguments: StatementArguments(chunk)
                )
                if found != nil { return true }
            }
            return false
        }, fallback: false)
    }

}
