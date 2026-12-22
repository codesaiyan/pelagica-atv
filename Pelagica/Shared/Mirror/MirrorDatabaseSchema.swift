//
//  MirrorDatabaseSchema.swift
//  Pelagica
//

import Foundation

nonisolated enum MirrorSchema {
    static let version = 3
    static let cacheSizeKiB = -8000
    static let journalSizeLimit = 8_388_608
    static let walCheckpointThreshold = 8_388_608
    static let mmapSize = 134_217_728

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
    CREATE INDEX IF NOT EXISTS idx_items_season
        ON items(season_id);

    CREATE TABLE IF NOT EXISTS collection_members (
        collection_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        sort_index INTEGER,
        PRIMARY KEY (collection_id, item_id)
    );
    CREATE INDEX IF NOT EXISTS idx_collection_members_item
        ON collection_members(item_id);

    CREATE TABLE IF NOT EXISTS sync_seen (
        library_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        PRIMARY KEY (library_id, item_id)
    );

    DROP INDEX IF EXISTS idx_items_resume;
    DROP INDEX IF EXISTS idx_collection_members_order;
    """

    /// Built off the launch path after sync, like Jellybeam's deferred index groups.
    /// New names let existing v3 mirrors roll over to the fixed definitions.
    static let deferredIndexes = """
    CREATE INDEX IF NOT EXISTS idx_items_resume_rank
        ON items(resume_rank ASC, id) WHERE resume_rank IS NOT NULL;
    CREATE INDEX IF NOT EXISTS idx_items_next_up
        ON items(next_up_rank ASC, id) WHERE next_up_rank IS NOT NULL;
    CREATE INDEX IF NOT EXISTS idx_items_grid
        ON items(library_id, item_type, sort_name COLLATE NOCASE, id);
    CREATE INDEX IF NOT EXISTS idx_items_favorite
        ON items(item_type, sort_name COLLATE NOCASE, id) WHERE is_favorite = 1;
    CREATE INDEX IF NOT EXISTS idx_collection_members_sorted
        ON collection_members(collection_id, sort_index, item_id);
    CREATE INDEX IF NOT EXISTS idx_items_next_up_series
        ON items(series_id, next_up_rank, id) WHERE next_up_rank IS NOT NULL;
    CREATE INDEX IF NOT EXISTS idx_items_leaf_state
        ON items(item_type, id, played, playback_position_ticks)
        WHERE item_type IN ('Movie', 'Episode');
    CREATE INDEX IF NOT EXISTS idx_items_episode_progress
        ON items(series_id)
        WHERE item_type = 'Episode' AND played = 0 AND playback_position_ticks > 0;
    CREATE INDEX IF NOT EXISTS idx_items_grid_progress
        ON items(library_id, item_type, sort_name COLLATE NOCASE, id)
        WHERE played = 0 AND playback_position_ticks > 0;
    """

    static let deferredIndexNames = [
        "idx_items_resume_rank",
        "idx_items_next_up",
        "idx_items_grid",
        "idx_items_favorite",
        "idx_collection_members_sorted",
        "idx_items_next_up_series",
        "idx_items_leaf_state",
        "idx_items_episode_progress",
        "idx_items_grid_progress"
    ]
}
