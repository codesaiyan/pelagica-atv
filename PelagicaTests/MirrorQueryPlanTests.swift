import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorQueryPlanTests {
    private static let coreQueries = [
        """
        SELECT rowid, id FROM items
        WHERE library_id = 'lib' AND item_type = 'Movie' AND location_type = 'FileSystem'
        ORDER BY sort_name COLLATE NOCASE, id LIMIT 60
        """,
        """
        SELECT * FROM items WHERE resume_rank IS NOT NULL
        ORDER BY resume_rank ASC, id LIMIT 20
        """,
        """
        SELECT item_id FROM collection_members WHERE collection_id = 'box0'
        AND (sort_index, item_id) > (
            SELECT sort_index, item_id FROM collection_members
            WHERE collection_id = 'box0' AND item_id = 'item0'
        )
        ORDER BY sort_index ASC, item_id ASC LIMIT 61
        """,
        """
        SELECT dto, id FROM items
        WHERE item_type = 'Episode' AND series_id = 'series' AND next_up_rank IS NOT NULL
        ORDER BY next_up_rank ASC, id ASC LIMIT 1
        """
    ]

    // Planner choices depend on data; force the indexes to check their definitions and coverage.
    private static let progressQueries = [
        """
        SELECT id, played, playback_position_ticks FROM items INDEXED BY idx_items_leaf_state
        WHERE item_type IN ('Movie', 'Episode')
        """,
        """
        SELECT dto, id FROM items
        WHERE library_id = 'lib-tv' AND item_type = 'Series'
          AND EXISTS (SELECT 1 FROM items ep INDEXED BY idx_items_episode_progress
              WHERE ep.series_id = items.id AND ep.item_type = 'Episode'
              AND ep.played = 0 AND ep.playback_position_ticks > 0)
        ORDER BY sort_name COLLATE NOCASE, id LIMIT 60
        """,
        """
        SELECT dto, id FROM items INDEXED BY idx_items_grid_progress
        WHERE library_id = 'lib-movies' AND item_type = 'Movie'
          AND played = 0 AND playback_position_ticks > 0
        ORDER BY sort_name COLLATE NOCASE, id LIMIT 60
        """
    ]

    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    private func insertPlanFixtures(_ database: MirrorDatabase) async {
        let inserted = await database.write { database in
            for index in 0..<1000 {
                let kind = index % 4
                let isMovie = kind == 0
                let isEpisode = kind == 1
                let itemType = isMovie ? "Movie" : isEpisode ? "Episode" : kind == 2 ? "Series" : "Season"
                let seriesID: String? = isEpisode ? "item\((index / 4) * 4 + 2)" : nil
                let played = index % 17 == 0 ? 1 : 0
                let position = index % 5 == 0 && played == 0 ? 120 : 0
                let bindings: [(any DatabaseValueConvertible)?] = [
                    "item\(index)",
                    isMovie ? "lib-movies" : "lib-tv",
                    seriesID,
                    itemType,
                    "Name \(index)",
                    "name \(index)",
                    index % 6 == 0 ? "Virtual" : "FileSystem",
                    index % 5 == 0 ? index % 20 : nil,
                    isEpisode && index % 3 == 0 ? index % 30 : nil,
                    played,
                    position,
                    Data(repeating: 0, count: 1024),
                    1000 + index
                ]
                try database.execute(
                    sql: """
                        INSERT INTO items (id, library_id, series_id, item_type, name, sort_name,
                            location_type, resume_rank, next_up_rank, played,
                            playback_position_ticks, dto, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                    arguments: StatementArguments(bindings)
                )
            }
            for index in 0..<500 {
                try database.execute(
                    sql: "INSERT INTO collection_members (collection_id, item_id, sort_index) VALUES (?, ?, ?)",
                    arguments: ["box\(index % 10)", "item\(index)", index % 100]
                )
            }
        }
        #expect(inserted)
        let analyzed = await database.write { database in
            try database.execute(sql: "ANALYZE")
        }
        #expect(analyzed)
    }

    private func plans(for queries: [String], in database: MirrorDatabase) async -> [String] {
        await database.read({ database in
            try queries.map { sql in
                try Row.fetchAll(database, sql: "EXPLAIN QUERY PLAN \(sql)")
                    .map { $0["detail"] as String }
                    .joined(separator: "\n")
            }
        }, fallback: [])
    }

    @Test func testCoreQueryPlansUseExpectedIndexes() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        _ = await database.ensureDeferredIndexes()
        await insertPlanFixtures(database)
        let indexNames = await database.read({ database in
            try String.fetchAll(database, sql: "SELECT name FROM sqlite_master WHERE type = 'index'")
        }, fallback: [])
        for name in [
            "idx_items_grid", "idx_items_next_up_series", "idx_items_leaf_state",
            "idx_items_episode_progress", "idx_items_grid_progress"
        ] {
            #expect(indexNames.contains(name))
        }
        let plans = await plans(for: Self.coreQueries, in: database)
        #expect(plans.count == 4)
        let grid = plans.count > 0 ? plans[0] : ""
        let resume = plans.count > 1 ? plans[1] : ""
        let boxSet = plans.count > 2 ? plans[2] : ""
        let nextEpisode = plans.count > 3 ? plans[3] : ""
        #expect(grid.contains("idx_items_grid"), "\(plans)")
        #expect(resume.contains("idx_items_resume_rank"), "\(plans)")
        #expect(boxSet.contains("idx_collection_members_sorted"), "\(plans)")
        #expect(nextEpisode.contains("idx_items_next_up_series"), "\(plans)")
    }

    @Test func testProgressQueryPlansUseExpectedIndexes() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        _ = await database.ensureDeferredIndexes()
        await insertPlanFixtures(database)
        let plans = await plans(for: Self.progressQueries, in: database)
        #expect(plans.count == 3)
        let leaf = plans.count > 0 ? plans[0] : ""
        let tvProgress: String = plans.count > 1 ? plans[1] : ""
        let gridProgress: String = plans.count > 2 ? plans[2] : ""
        #expect(leaf.contains("idx_items_leaf_state"), "\(plans)")
        #expect(tvProgress.contains("idx_items_episode_progress"), "\(plans)")
        #expect(gridProgress.contains("idx_items_grid_progress"), "\(plans)")
    }
}
