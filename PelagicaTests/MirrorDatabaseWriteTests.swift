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

    @Test func testUpsertDetectsUserDataChangeWithStoredDTO() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        var firstDTO = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        firstDTO.userData = UserItemDataDto(
            isFavorite: false,
            isPlayed: false,
            key: "movie-1",
            playCount: 0,
            playbackPositionTicks: 0
        )
        let first = try #require(MirrorItemRecord(dto: firstDTO))
        var secondDTO = firstDTO
        secondDTO.userData = UserItemDataDto(
            isFavorite: false,
            isPlayed: true,
            key: "movie-1",
            playCount: 1,
            playbackPositionTicks: 120
        )
        let second = try #require(MirrorItemRecord(dto: secondDTO))
        #expect(first.dto == second.dto)

        let inserted = await database.writeResult { database in
            try MirrorSQL.upsert(first, updatedAt: 1_000, skipUnchanged: true, in: database)
        }
        #expect(inserted == true)
        let updated = await database.writeResult { database in
            try MirrorSQL.upsert(second, updatedAt: 2_000, skipUnchanged: true, in: database)
        }
        #expect(updated == true)
        let item = await database.item(id: "movie-1")
        #expect(item?.userData?.isPlayed == true)
        #expect(item?.userData?.playCount == 1)
        #expect(item?.userData?.playbackPositionTicks == 120)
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
