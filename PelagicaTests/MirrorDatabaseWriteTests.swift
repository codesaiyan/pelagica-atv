import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorDatabaseWriteTests {
    private actor Flag {
        private(set) var value = false

        func set() {
            value = true
        }
    }

    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    private func waitForSignal(_ semaphore: DispatchSemaphore) {
        semaphore.wait()
    }

    @Test func testRemoveItemsCascadesAndDeletesMembers() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let show = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "series-1", name: "Show", type: .series),
            libraryID: "lib-tv"
        ))
        let episode = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "ep-1", name: "Ep", type: .episode),
            libraryID: "lib-tv",
            flattenParentTo: "series-1"
        ))
        let inserted = await database.upsert([show, episode], fetchStartedAt: Date())
        #expect(inserted)
        _ = await database.setCollectionMembers(collectionID: "series-1", members: [("ep-1", 0)])

        let missing = await database.removeItems(ids: ["missing"])
        #expect(missing.isEmpty)
        let removed = await database.removeItems(ids: ["series-1"])
        #expect(Set(removed) == ["series-1", "ep-1"])
        let episodeItem = await database.item(id: "ep-1")
        #expect(episodeItem == nil)
        let showItem = await database.item(id: "series-1")
        #expect(showItem == nil)
        let members = await database.read({ database in
            try String.fetchAll(
                database,
                sql: "SELECT item_id FROM collection_members WHERE collection_id = ?",
                arguments: ["series-1"]
            )
        }, fallback: ["unexpected"])
        #expect(members.isEmpty)
    }

    @Test func testPruneLibraryDeletesUnkeptItems() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let keep = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "Keep", type: .movie),
            libraryID: "lib-movies"
        ))
        let drop = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-2", name: "Drop", type: .movie),
            libraryID: "lib-movies"
        ))
        let inserted = await database.upsert([keep, drop], fetchStartedAt: Date())
        #expect(inserted)
        _ = await database.setCollectionMembers(
            collectionID: "box", members: [("movie-1", 0), ("movie-2", 1)]
        )
        let maxRow = await database.maxItemRowID()
        let pruned = await database.pruneLibrary(
            libraryID: "lib-movies",
            keeping: ["movie-1"],
            sinceRowID: maxRow
        )
        #expect(pruned)
        let keptItem = await database.item(id: "movie-1")
        #expect(keptItem?.id == "movie-1")
        let droppedItem = await database.item(id: "movie-2")
        #expect(droppedItem == nil)
        let remainingMembers = await database.read({ database in
            try String.fetchAll(
                database,
                sql: "SELECT item_id FROM collection_members WHERE collection_id = 'box'"
            )
        }, fallback: [])
        #expect(remainingMembers == ["movie-1"])
    }

    @Test func testSetCollectionMembersWritesOnlyDelta() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        _ = await database.setCollectionMembers(collectionID: "box", members: [("a", 0), ("b", 1)])
        _ = await database.setCollectionMembers(collectionID: "box", members: [("a", 0), ("b", 1)])
        let same = await database.read({ database in
            try String.fetchAll(
                database,
                sql: """
                    SELECT item_id || ':' || sort_index FROM collection_members
                    WHERE collection_id = ? ORDER BY item_id
                    """,
                arguments: ["box"]
            )
        }, fallback: [])
        #expect(same == ["a:0", "b:1"])

        _ = await database.setCollectionMembers(collectionID: "box", members: [("b", 0), ("c", 2)])
        let delta = await database.read({ database in
            try String.fetchAll(
                database,
                sql: """
                    SELECT item_id || ':' || sort_index FROM collection_members
                    WHERE collection_id = ? ORDER BY item_id
                    """,
                arguments: ["box"]
            )
        }, fallback: [])
        #expect(delta == ["b:0", "c:2"])
    }

    @Test func testReplaceViewsDeletesRevokedLibraryItems() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movies = MirrorView(
            id: "lib-movies",
            name: "Movies",
            collectionType: "movies",
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        _ = await database.replaceViews([movies])
        await database.setMeta("library_synced_lib-movies", "1")
        let movie = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "Movie", type: .movie),
            libraryID: "lib-movies"
        ))
        let inserted = await database.upsert([movie], fetchStartedAt: Date())
        #expect(inserted)

        _ = await database.replaceViews([])
        let item = await database.item(id: "movie-1")
        #expect(item == nil)
        let views = await database.views()
        #expect(views.isEmpty)
        let synced = await database.meta("library_synced_lib-movies")
        #expect(synced == nil)
    }

    private func insertPlanFixtures(_ database: MirrorDatabase) async {
        let inserted = await database.write { database in
            for index in 0..<1000 {
                let isEpisode = index % 2 == 1
                let bindings: [(any DatabaseValueConvertible)?] = [
                    "item\(index)",
                    isEpisode ? "lib-tv" : "lib-movies",
                    isEpisode ? "series\(index % 50)" : nil,
                    isEpisode ? "Episode" : "Movie",
                    "Name \(index)",
                    "name \(index)",
                    index % 6 == 0 ? "Virtual" : "FileSystem",
                    index % 5 == 0 ? index % 20 : nil,
                    isEpisode && index % 3 == 0 ? index % 30 : nil,
                    Data(repeating: 0, count: 1024),
                    1000 + index
                ]
                try database.execute(
                    sql: """
                        INSERT INTO items (id, library_id, series_id, item_type, name, sort_name,
                            location_type, resume_rank, next_up_rank, dto, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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

    @Test func testQueryPlansUseExpectedIndexes() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        _ = await database.ensureDeferredIndexes()
        await insertPlanFixtures(database)
        let indexNames = await database.read({ database in
            try String.fetchAll(database, sql: "SELECT name FROM sqlite_master WHERE type = 'index'")
        }, fallback: [])
        #expect(indexNames.contains("idx_items_grid"))
        #expect(indexNames.contains("idx_items_next_up_series"))
        let queries = [
            """
            SELECT rowid, id FROM items
            WHERE library_id = 'lib' AND item_type = 'Movie' AND location_type = 'FileSystem'
            ORDER BY sort_name COLLATE NOCASE, id LIMIT 60
            """,
            """
            SELECT * FROM items WHERE resume_rank IS NOT NULL
            ORDER BY resume_rank ASC, id LIMIT 20
            """,
            "SELECT item_id FROM collection_members WHERE collection_id = 'box' ORDER BY sort_index ASC, item_id ASC",
            """
            SELECT dto, id FROM items
            WHERE item_type = 'Episode' AND series_id = 'series' AND next_up_rank IS NOT NULL
            ORDER BY next_up_rank ASC, id ASC LIMIT 1
            """
        ]
        let plans = await database.read({ database in
            try queries.map { sql in
                try Row.fetchAll(database, sql: "EXPLAIN QUERY PLAN \(sql)")
                    .map { $0["detail"] as String }
                    .joined(separator: "\n")
            }
        }, fallback: [])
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

    @Test func testWaitUntilIdleWaitsForInFlightCall() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let started = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let readTask = Task {
            await database.read({ _ in
                started.signal()
                release.wait()
                return true
            }, fallback: false)
        }
        await Task.detached { waitForSignal(started) }.value
        let idle = Flag()
        let waitTask = Task {
            await database.waitUntilIdle()
            await idle.set()
        }
        try await Task.sleep(for: .milliseconds(50))
        let idleBeforeRelease = await idle.value
        #expect(!idleBeforeRelease)
        release.signal()
        _ = await readTask.value
        await waitTask.value
        let idleAfterRelease = await idle.value
        #expect(idleAfterRelease)
    }
}
