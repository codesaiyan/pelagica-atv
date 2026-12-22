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
    """

    private static let upsertUnchangedGuard = """
     AND (
        items.dto IS NOT excluded.dto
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

    static let userDataColumns = """
    played, playback_position_ticks, play_count, is_favorite, unplayed_item_count, last_played_date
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
        try Int64.fetchOne(
            database,
            sql: upsertSQL(skipUnchanged: skipUnchanged),
            arguments: StatementArguments(bindings(record, updatedAt: updatedAt))
        ) != nil
    }

    /// Deletes items and their collection members in chunks, returning ids that existed.
    /// Deletes items from revoked libraries and their collection member rows.
    static func deleteRevokedItems(in database: Database) throws {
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
