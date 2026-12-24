//
//  MirrorUserDataBatch.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

private nonisolated enum MergedUserDataSQL {
    static let update = """
    UPDATE items SET
        played = COALESCE(
            (SELECT u.played FROM incoming_user_data u WHERE u.id = items.id), played
        ),
        playback_position_ticks = COALESCE(
            (SELECT u.playback_position_ticks
             FROM incoming_user_data u WHERE u.id = items.id),
            playback_position_ticks
        ),
        play_count = COALESCE(
            (SELECT u.play_count FROM incoming_user_data u WHERE u.id = items.id),
            play_count
        ),
        is_favorite = COALESCE(
            (SELECT u.is_favorite FROM incoming_user_data u WHERE u.id = items.id),
            is_favorite
        ),
        unplayed_item_count = COALESCE(
            (SELECT u.unplayed_item_count
             FROM incoming_user_data u WHERE u.id = items.id),
            unplayed_item_count
        ),
        last_played_date = COALESCE(
            (SELECT u.last_played_date
             FROM incoming_user_data u WHERE u.id = items.id),
            last_played_date
        ),
        updated_at = ?
    WHERE items.id IN (SELECT id FROM incoming_user_data)
      AND (
        items.played IS NOT COALESCE(
            (SELECT u.played FROM incoming_user_data u WHERE u.id = items.id), items.played
        )
        OR items.playback_position_ticks IS NOT COALESCE(
            (SELECT u.playback_position_ticks
             FROM incoming_user_data u WHERE u.id = items.id),
            items.playback_position_ticks
        )
        OR items.play_count IS NOT COALESCE(
            (SELECT u.play_count FROM incoming_user_data u WHERE u.id = items.id),
            items.play_count
        )
        OR items.is_favorite IS NOT COALESCE(
            (SELECT u.is_favorite FROM incoming_user_data u WHERE u.id = items.id),
            items.is_favorite
        )
        OR items.unplayed_item_count IS NOT COALESCE(
            (SELECT u.unplayed_item_count
             FROM incoming_user_data u WHERE u.id = items.id),
            items.unplayed_item_count
        )
        OR items.last_played_date IS NOT COALESCE(
            (SELECT u.last_played_date
             FROM incoming_user_data u WHERE u.id = items.id),
            items.last_played_date
        )
      )
    RETURNING id
    """
}

nonisolated struct MirrorUserDataApplyResult: Sendable {
    let changedIDs: [String]
    let watchChanged: Bool

    static let empty = MirrorUserDataApplyResult(changedIDs: [], watchChanged: false)
}

nonisolated enum AcceptedUserStateEntry: Sendable {
    case update(id: String, before: MirrorUserDataColumns, after: MirrorUserDataColumns)
    case insert(MirrorItemRecord)
}

nonisolated func acceptedUserStateRecords(
    _ request: UserStateWriteRequest,
    in database: Database
) throws -> [AcceptedUserStateEntry] {
    let candidates = collectUserStateCandidates(request)
    guard !candidates.order.isEmpty else { return [] }

    try MirrorSQL.replaceTempIDs(candidates.order, in: "incoming_state", database: database)
    let existing = try existingUserState(in: database)
    var entries: [AcceptedUserStateEntry] = []
    var encoder: JSONEncoder?
    for id in candidates.order {
        if let state = existing[id] {
            if state.updatedAt >= request.sinceMillis { continue }
            guard let dto = candidates.firstDTO[id] else { continue }
            let after = MirrorUserDataColumns(dto: dto)
            guard state.columns != after else { continue }
            entries.append(.update(
                id: id,
                before: state.columns,
                after: after
            ))
        } else {
            guard let dto = candidates.insertDTO[id] else { continue }
            let activeEncoder = encoder ?? MirrorJSON.makeEncoder()
            encoder = activeEncoder
            guard let record = MirrorItemRecord(dto: dto, encoder: activeEncoder) else { continue }
            entries.append(.insert(record))
        }
    }
    try database.execute(sql: "DELETE FROM incoming_state")
    return entries
}

private nonisolated func collectUserStateCandidates(
    _ request: UserStateWriteRequest
) -> MirrorDatabase.UserStateCandidates {
    var order: [String] = []
    var firstDTO: [String: BaseItemDto] = [:]
    var insertDTO: [String: BaseItemDto] = [:]
    for (list, mayInsert) in [(request.dtos, false), (request.resume, true)] {
        for dto in list {
            guard let id = dto.id, !id.isEmpty, !request.skip.contains(id) else { continue }
            if firstDTO[id] == nil {
                order.append(id)
                firstDTO[id] = dto
            }
            if mayInsert {
                insertDTO[id] = dto
            }
        }
    }
    return MirrorDatabase.UserStateCandidates(
        order: order, firstDTO: firstDTO, insertDTO: insertDTO
    )
}

private nonisolated func existingUserState(
    in database: Database
) throws -> [String: (updatedAt: Int64, columns: MirrorUserDataColumns)] {
    let rows = try Row.fetchAll(
        database,
        sql: """
            SELECT s.id AS item_id, i.updated_at, i.played, i.playback_position_ticks,
                i.play_count, i.is_favorite, i.unplayed_item_count, i.last_played_date
            FROM incoming_state s
            LEFT JOIN items i ON i.id = s.id
            """
    )
    var existing: [String: (updatedAt: Int64, columns: MirrorUserDataColumns)] = [:]
    for row in rows {
        let updatedAt: Int64? = row["updated_at"]
        guard let updatedAt else { continue }
        let id: String = row["item_id"]
        existing[id] = (updatedAt, MirrorUserDataColumns(row: row))
    }
    return existing
}

nonisolated func writeAcceptedUserState(
    _ entries: [AcceptedUserStateEntry],
    nowMillis: Int64,
    in database: Database
) throws -> [String] {
    var changed: [String] = []
    for entry in entries {
        switch entry {
        case let .update(id, before, after):
            try database.execute(
                sql: """
                    UPDATE items SET played = ?, playback_position_ticks = ?, play_count = ?,
                        is_favorite = ?, unplayed_item_count = ?, last_played_date = ?,
                        updated_at = ?
                    WHERE id = ? AND updated_at <= ?
                    """,
                arguments: [
                    after.played, after.playbackPositionTicks, after.playCount,
                    after.isFavorite, after.unplayedItemCount, after.lastPlayedDate,
                    nowMillis, id, nowMillis
                ]
            )
            if database.changesCount > 0, before != after {
                changed.append(id)
            }
        case let .insert(record):
            if try MirrorSQL.upsert(record, updatedAt: nowMillis, skipUnchanged: false, in: database) {
                changed.append(record.id)
            }
        }
    }
    return changed
}

extension MirrorDatabase {
    fileprivate nonisolated struct UserStateCandidates: Sendable {
        let order: [String]
        let firstDTO: [String: BaseItemDto]
        let insertDTO: [String: BaseItemDto]
    }

    private nonisolated struct UserDataPatch: Sendable {
        var played: Int?
        var playbackPositionTicks: Int?
        var playCount: Int?
        var isFavorite: Int?
        var unplayedItemCount: Int?
        var lastPlayedDate: Double?

        mutating func merge(_ data: UserItemDataDto) {
            if let isPlayed = data.isPlayed { played = isPlayed ? 1 : 0 }
            if let ticks = data.playbackPositionTicks { playbackPositionTicks = ticks }
            if let playCount = data.playCount { self.playCount = playCount }
            if let favorite = data.isFavorite { isFavorite = favorite ? 1 : 0 }
            if let unplayed = data.unplayedItemCount { unplayedItemCount = unplayed }
            if let lastPlayed = data.lastPlayedDate {
                lastPlayedDate = lastPlayed.timeIntervalSince1970
            }
        }
    }

    private nonisolated struct MergedUserData: Sendable {
        let order: [String]
        let patches: [String: UserDataPatch]
    }

    /// Patches user data from a WebSocket `UserDataChanged` message without touching DTO blobs.
    func applyUserData(_ updates: [UserItemDataDto]) async -> [String] {
        await applyUserDataResult(updates).changedIDs
    }

    func applyUserDataResult(_ updates: [UserItemDataDto]) async -> MirrorUserDataApplyResult {
        guard !updates.isEmpty else { return .empty }
        var merged = Self.mergeUserDataUpdates(updates)
        let now = Date()
        pendingLocalWrites = pendingLocalWrites.filter { $0.value > now }
        if !pendingLocalWrites.isEmpty {
            let pending = Set(pendingLocalWrites.keys)
            merged = MergedUserData(
                order: merged.order.filter { !pending.contains($0) },
                patches: merged.patches.filter { !pending.contains($0.key) }
            )
        }
        guard !merged.order.isEmpty else { return .empty }
        let updatesToWrite = merged
        let nowMillis = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
        let result = await writeResult { database -> MirrorUserDataApplyResult in
            try Self.writeMergedUserData(updatesToWrite, nowMillis: nowMillis, in: database)
        }
        let applied = result ?? .empty
        if !applied.changedIDs.isEmpty {
            emit(applied.watchChanged ? .continueWatching : .favorites)
        }
        return applied
    }

    private nonisolated static func mergeUserDataUpdates(
        _ updates: [UserItemDataDto]
    ) -> MergedUserData {
        var order: [String] = []
        var patches: [String: UserDataPatch] = [:]
        for data in updates {
            let rawID = data.itemID ?? data.key
            guard !rawID.isEmpty else { continue }
            if patches[rawID] == nil { order.append(rawID) }
            var patch = patches[rawID] ?? UserDataPatch()
            patch.merge(data)
            patches[rawID] = patch
        }
        return MergedUserData(order: order, patches: patches)
    }

    private nonisolated static func writeMergedUserData(
        _ merged: MergedUserData,
        nowMillis: Int64,
        in database: Database
    ) throws -> MirrorUserDataApplyResult {
        try insertUserDataPatches(merged, in: database)
        let watchIDs = try watchFieldChangedIDs(in: database)
        let touchedIDs = try updateUserDataPatches(nowMillis: nowMillis, in: database)
        try database.execute(sql: "DELETE FROM incoming_user_data")
        let changedIDs = merged.order.filter { touchedIDs.contains($0) }
        return MirrorUserDataApplyResult(
            changedIDs: changedIDs,
            watchChanged: !touchedIDs.isDisjoint(with: watchIDs)
        )
    }

    private nonisolated static func watchFieldChangedIDs(in database: Database) throws -> Set<String> {
        let ids = try String.fetchAll(
            database,
            sql: """
                SELECT i.id FROM items i
                JOIN incoming_user_data u ON u.id = i.id
                WHERE i.played IS NOT COALESCE(u.played, i.played)
                   OR i.playback_position_ticks IS NOT COALESCE(
                        u.playback_position_ticks, i.playback_position_ticks
                   )
                   OR i.play_count IS NOT COALESCE(u.play_count, i.play_count)
                   OR i.unplayed_item_count IS NOT COALESCE(
                        u.unplayed_item_count, i.unplayed_item_count
                   )
                   OR i.last_played_date IS NOT COALESCE(u.last_played_date, i.last_played_date)
                """
        )
        return Set(ids)
    }

    private nonisolated static func insertUserDataPatches(
        _ merged: MergedUserData,
        in database: Database
    ) throws {
        try database.execute(
            sql: """
                CREATE TEMP TABLE IF NOT EXISTS incoming_user_data (
                    id TEXT PRIMARY KEY,
                    played INTEGER,
                    playback_position_ticks INTEGER,
                    play_count INTEGER,
                    is_favorite INTEGER,
                    unplayed_item_count INTEGER,
                    last_played_date REAL
                )
                """
        )
        try database.execute(sql: "DELETE FROM incoming_user_data")
        for start in stride(from: 0, to: merged.order.count, by: 100) {
            let chunk = Array(merged.order[start..<min(start + 100, merged.order.count)])
            let marks = chunk.map { _ in "(?, ?, ?, ?, ?, ?, ?)" }.joined(separator: ", ")
            var arguments: [(any DatabaseValueConvertible)?] = []
            arguments.reserveCapacity(chunk.count * 7)
            for id in chunk {
                let patch = merged.patches[id] ?? UserDataPatch()
                arguments.append(id)
                arguments.append(patch.played)
                arguments.append(patch.playbackPositionTicks)
                arguments.append(patch.playCount)
                arguments.append(patch.isFavorite)
                arguments.append(patch.unplayedItemCount)
                arguments.append(patch.lastPlayedDate)
            }
            try database.execute(
                sql: """
                    INSERT INTO incoming_user_data (
                        id, played, playback_position_ticks, play_count,
                        is_favorite, unplayed_item_count, last_played_date
                    ) VALUES \(marks)
                    """,
                arguments: StatementArguments(arguments)
            )
        }
    }

    private nonisolated static func updateUserDataPatches(
        nowMillis: Int64,
        in database: Database
    ) throws -> Set<String> {
        let rows = try Row.fetchAll(
            database,
            sql: MergedUserDataSQL.update,
            arguments: [nowMillis]
        )
        var touchedIDs = Set<String>()
        for row in rows {
            let id: String = row["id"]
            touchedIDs.insert(id)
        }
        return touchedIDs
    }
}
