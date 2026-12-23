//
//  MirrorDatabaseSQL.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorSQL {
    static let itemSelect = """
    SELECT items.dto, items.id, items.played, items.playback_position_ticks, items.play_count,
           items.is_favorite, items.unplayed_item_count, items.last_played_date
    FROM items
    """

    private static let upsertHead = """
    INSERT INTO items (
        id, parent_id, library_id, series_id, season_id, item_type, sort_name,
        index_number, parent_index_number, runtime_ticks, date_created, played,
        playback_position_ticks, play_count, is_favorite, unplayed_item_count,
        location_type, last_played_date, resume_rank, next_up_rank, dto, updated_at
    ) VALUES (
        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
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
        sort_name = excluded.sort_name,
        index_number = excluded.index_number,
        parent_index_number = excluded.parent_index_number,
        runtime_ticks = excluded.runtime_ticks,
        date_created = excluded.date_created,
        played = excluded.played,
        playback_position_ticks = excluded.playback_position_ticks,
        play_count = excluded.play_count,
        is_favorite = excluded.is_favorite,
        unplayed_item_count = excluded.unplayed_item_count,
        location_type = excluded.location_type,
        last_played_date = excluded.last_played_date,
        resume_rank = COALESCE(excluded.resume_rank, items.resume_rank),
        next_up_rank = COALESCE(excluded.next_up_rank, items.next_up_rank),
        dto = excluded.dto,
        updated_at = excluded.updated_at
    WHERE excluded.updated_at >= items.updated_at
    """

    private static let upsertUnchangedGuard = """
     AND (
        items.dto IS NOT excluded.dto
        OR items.played IS NOT excluded.played
        OR items.playback_position_ticks IS NOT excluded.playback_position_ticks
        OR items.play_count IS NOT excluded.play_count
        OR items.is_favorite IS NOT excluded.is_favorite
        OR items.unplayed_item_count IS NOT excluded.unplayed_item_count
        OR items.last_played_date IS NOT excluded.last_played_date
        OR (excluded.library_id IS NOT NULL AND items.library_id IS NOT excluded.library_id)
        OR (excluded.resume_rank IS NOT NULL AND items.resume_rank IS NOT excluded.resume_rank)
        OR (excluded.next_up_rank IS NOT NULL AND items.next_up_rank IS NOT excluded.next_up_rank)
        OR (
            CASE
                WHEN EXISTS (SELECT 1 FROM views v WHERE v.id = excluded.parent_id) THEN excluded.parent_id
                WHEN EXISTS (SELECT 1 FROM views v WHERE v.id = items.parent_id) THEN items.parent_id
                ELSE excluded.parent_id
            END IS NOT items.parent_id
        )
    )
    """

    static func upsertSQL(skipUnchanged: Bool, returning: String = "rowid") -> String {
        var sql = upsertHead
        if skipUnchanged { sql += upsertUnchangedGuard }
        sql += "\nRETURNING \(returning)"
        return sql
    }

    static func meta(_ key: String, in database: Database) throws -> String? {
        try String.fetchOne(database, sql: "SELECT value FROM meta WHERE key = ?", arguments: [key])
    }

    static func isReady(in database: Database) throws -> Bool {
        guard try meta("last_views_sync", in: database) != nil else { return false }
        return try Int.fetchOne(database, sql: "SELECT 1 FROM items LIMIT 1") != nil
    }

    static func views(in database: Database) throws -> [MirrorView] {
        try MirrorView.fetchAll(
            database,
            sql: """
                SELECT id, name, collection_type, item_type, sort_index FROM views
                ORDER BY sort_index ASC, name COLLATE NOCASE ASC
                """
        )
    }

    static func queryItems(
        in database: Database,
        orderBy: String,
        whereClause: String,
        limit: Int
    ) throws -> [BaseItemDto] {
        try queryItemSQL(database, "\(itemSelect) WHERE \(whereClause) ORDER BY \(orderBy) LIMIT ?", [limit])
    }

    static func queryItemSQL(
        _ database: Database,
        _ sql: String,
        _ arguments: StatementArguments = []
    ) throws -> [BaseItemDto] {
        let decoder = MirrorJSON.makeDecoder()
        return try Row.fetchAll(database, sql: sql, arguments: arguments).compactMap {
            MirrorRows.item($0, decoder: decoder)
        }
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
        skipUnchanged: Bool,
        in database: Database
    ) throws -> Bool {
        let itemChanged = try Int64.fetchOne(
            database,
            sql: upsertSQL(skipUnchanged: skipUnchanged),
            arguments: StatementArguments(bindings(record, updatedAt: updatedAt))
        ) != nil
        let castChanged = try replaceCast(record.cast, itemID: record.id, in: database)
        return itemChanged || castChanged
    }

    private static func replaceCast(
        _ cast: [MirrorCastMember]?,
        itemID: String,
        in database: Database
    ) throws -> Bool {
        guard let cast else { return false }
        let loaded = try Int.fetchOne(
            database,
            sql: "SELECT 1 FROM item_cast WHERE item_id = ? AND sort_index = -1",
            arguments: [itemID]
        ) != nil
        let existing = try Row.fetchAll(
            database,
            sql: """
                SELECT person_id, name, role, image_tag FROM item_cast
                WHERE item_id = ? AND sort_index >= 0 ORDER BY sort_index ASC
                """,
            arguments: [itemID]
        ).compactMap { MirrorCastMember(row: $0) }
        guard !loaded || existing != cast else { return false }
        try database.execute(sql: "DELETE FROM item_cast WHERE item_id = ?", arguments: [itemID])
        try database.execute(
            sql: "INSERT INTO item_cast (item_id, sort_index) VALUES (?, -1)",
            arguments: [itemID]
        )
        for (index, member) in cast.enumerated() {
            try database.execute(
                sql: """
                    INSERT INTO item_cast (item_id, sort_index, person_id, name, role, image_tag)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                arguments: [itemID, index, member.id, member.name, member.role, member.imageTag]
            )
        }
        return true
    }

    /// Deletes items and their collection members in chunks, returning ids that existed.
    /// Deletes items from revoked libraries and their collection member rows.
    static func deleteRevokedItems(in database: Database) throws {
        try database.execute(
            sql: """
                DELETE FROM item_cast
                WHERE item_id IN (
                    SELECT id FROM items
                    WHERE library_id IS NOT NULL AND library_id NOT IN (SELECT id FROM incoming_views)
                )
                """
        )
        try database.execute(
            sql: """
                DELETE FROM collection_members
                WHERE collection_id IN (
                    SELECT id FROM items
                    WHERE library_id IS NOT NULL AND library_id NOT IN (SELECT id FROM incoming_views)
                ) OR item_id IN (
                    SELECT id FROM items
                    WHERE library_id IS NOT NULL AND library_id NOT IN (SELECT id FROM incoming_views)
                )
                """
        )
        try database.execute(
            sql: """
                DELETE FROM items
                WHERE library_id IS NOT NULL AND library_id NOT IN (SELECT id FROM incoming_views)
                """
        )
    }

    static func deleteItems(_ ids: [String], in database: Database) throws -> [String] {
        guard !ids.isEmpty else { return [] }
        var removed: [String] = []
        for start in stride(from: 0, to: ids.count, by: 400) {
            let chunk = Array(ids[start..<min(start + 400, ids.count)])
            let marks = chunk.map { _ in "?" }.joined(separator: ", ")
            let existing = try String.fetchAll(
                database,
                sql: "SELECT id FROM items WHERE id IN (\(marks))",
                arguments: StatementArguments(chunk)
            )
            guard !existing.isEmpty else { continue }
            removed.append(contentsOf: existing)
            let existingMarks = existing.map { _ in "?" }.joined(separator: ", ")
            try database.execute(
                sql: "DELETE FROM item_cast WHERE item_id IN (\(existingMarks))",
                arguments: StatementArguments(existing)
            )
            try database.execute(
                sql: """
                    DELETE FROM collection_members
                    WHERE collection_id IN (\(existingMarks)) OR item_id IN (\(existingMarks))
                    """,
                arguments: StatementArguments(existing + existing)
            )
            try database.execute(
                sql: "DELETE FROM items WHERE id IN (\(existingMarks))",
                arguments: StatementArguments(existing)
            )
        }
        return removed
    }

    static func bindings(_ record: MirrorItemRecord, updatedAt: Int64) -> [(any DatabaseValueConvertible)?] {
        [
            record.id,
            record.parentID,
            record.libraryID,
            record.seriesID,
            record.seasonID,
            record.itemType,
            record.sortName,
            record.indexNumber,
            record.parentIndexNumber,
            record.runtimeTicks,
            record.dateCreated,
            record.played ? 1 : 0,
            record.playbackPositionTicks,
            record.playCount,
            record.isFavorite ? 1 : 0,
            record.unplayedItemCount,
            record.locationType,
            record.lastPlayedDate,
            record.resumeRank,
            record.nextUpRank,
            record.dto,
            updatedAt
        ]
    }
}

extension MirrorSQL {
    /// Replaces the rows in an existing temp ID table. Table names are internal constants.
    nonisolated static func replaceTempIDs<S: Sequence>(
        _ ids: S,
        in table: String,
        database: Database
    ) throws where S.Element == String {
        try database.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS \(table) (id TEXT PRIMARY KEY)")
        try database.execute(sql: "DELETE FROM \(table)")
        var chunk: [String] = []
        chunk.reserveCapacity(400)
        for id in ids {
            chunk.append(id)
            if chunk.count == 400 {
                try insertTempIDs(chunk, into: table, database: database)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        if !chunk.isEmpty {
            try insertTempIDs(chunk, into: table, database: database)
        }
    }

    private nonisolated static func insertTempIDs(
        _ ids: [String],
        into table: String,
        database: Database
    ) throws {
        let marks = ids.map { _ in "(?)" }.joined(separator: ", ")
        try database.execute(
            sql: "INSERT OR IGNORE INTO \(table) (id) VALUES \(marks)",
            arguments: StatementArguments(ids)
        )
    }
}

extension MirrorItemRecord {
    /// Copy of a record with new rank values, without re-encoding the DTO.
    nonisolated init(dtoRecord: MirrorItemRecord, resumeRank: Int?, nextUpRank: Int?) {
        id = dtoRecord.id
        dto = dtoRecord.dto
        parentID = dtoRecord.parentID
        libraryID = dtoRecord.libraryID
        seriesID = dtoRecord.seriesID
        seasonID = dtoRecord.seasonID
        itemType = dtoRecord.itemType
        originalTitle = dtoRecord.originalTitle
        sortName = dtoRecord.sortName
        indexNumber = dtoRecord.indexNumber
        parentIndexNumber = dtoRecord.parentIndexNumber
        runtimeTicks = dtoRecord.runtimeTicks
        dateCreated = dtoRecord.dateCreated
        played = dtoRecord.played
        playbackPositionTicks = dtoRecord.playbackPositionTicks
        playCount = dtoRecord.playCount
        isFavorite = dtoRecord.isFavorite
        unplayedItemCount = dtoRecord.unplayedItemCount
        locationType = dtoRecord.locationType
        lastPlayedDate = dtoRecord.lastPlayedDate
        cast = dtoRecord.cast
        self.resumeRank = resumeRank
        self.nextUpRank = nextUpRank
    }
}
