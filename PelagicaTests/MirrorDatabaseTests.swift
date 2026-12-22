import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorDatabaseTests {
    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    @Test func testMetaReadWriteClear() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let missing = await database.meta("missing")
        #expect(missing == nil)
        await database.setMeta("key", "value")
        let value = await database.meta("key")
        #expect(value == "value")
        await database.setMeta("key", "other")
        let updated = await database.meta("key")
        #expect(updated == "other")
        await database.clearMeta("key")
        let cleared = await database.meta("key")
        #expect(cleared == nil)
    }

    @Test func testViewsAndReadiness() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let readyInitially = await database.isReady()
        #expect(!readyInitially)

        let movies = MirrorView(
            id: "lib-movies",
            name: "Movies",
            collectionType: "movies",
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        let tvLibrary = MirrorView(
            id: "lib-tv",
            name: "TV",
            collectionType: "tvshows",
            itemType: "CollectionFolder",
            sortIndex: 1
        )
        let firstChange = await database.replaceViews([movies])
        #expect(firstChange)
        let sameChange = await database.replaceViews([movies])
        #expect(!sameChange)
        _ = await database.replaceViews([movies, tvLibrary])

        let views = await database.views()
        #expect(views.map(\.id) == ["lib-movies", "lib-tv"])
        #expect(views.first?.collection == .movies)
        #expect(views.first?.rootItemKind == .movie)
        #expect(views.first?.isSupportedLibrary == true)

        await database.setMeta("last_views_sync", "1")
        let readyWithoutItems = await database.isReady()
        #expect(!readyWithoutItems)

        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        let record = try #require(MirrorItemRecord(dto: movie, libraryID: "lib-movies"))
        let inserted = await database.upsert([record], fetchStartedAt: Date())
        #expect(inserted)
        let ready = await database.isReady()
        #expect(ready)

        let librarySynced = await database.isLibrarySynced("lib-movies")
        #expect(!librarySynced)
        let favoritesSynced = await database.isFavoritesSynced()
        #expect(!favoritesSynced)
    }

    @Test func testDeferredIndexesBuildOnce() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let first = await database.ensureDeferredIndexes()
        #expect(first)
        let second = await database.ensureDeferredIndexes()
        #expect(!second)
        _ = await database.write { database in
            try database.execute(sql: "DROP INDEX IF EXISTS idx_items_resume_rank")
        }
        let rebuilt = await database.ensureDeferredIndexes()
        #expect(rebuilt)
    }

    @Test func testLocalUserDataWritesUpdateLeafState() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        let record = try #require(MirrorItemRecord(dto: movie, libraryID: "lib-movies"))
        let inserted = await database.upsert([record], fetchStartedAt: Date())
        #expect(inserted)

        await database.markLocalUserData(itemID: "movie-1", isPlayed: true)
        let afterPlayed = await database.localLeafState()
        #expect(afterPlayed.played.contains("movie-1"))
        #expect(!afterPlayed.inProgress.contains("movie-1"))
        #expect(afterPlayed.known.contains("movie-1"))

        await database.markLocalUserData(itemID: "movie-1", isPlayed: false, playbackPositionTicks: 120)
        let afterProgress = await database.localLeafState()
        #expect(!afterProgress.played.contains("movie-1"))
        #expect(afterProgress.inProgress.contains("movie-1"))

        let touched = await database.applyUserData([
            UserItemDataDto(key: "movie-1", playbackPositionTicks: 240)
        ])
        #expect(touched == ["movie-1"])

        let pending = await database.pendingLocalWriteIDs()
        #expect(pending.contains("movie-1"))

        let item = await database.item(id: "movie-1")
        #expect(item?.id == "movie-1")

        let parents = await database.parentIDs(for: ["movie-1"])
        #expect(parents.isEmpty)
        let ids = await database.libraryIDs(for: ["movie-1"])
        #expect(ids["movie-1"] == "lib-movies")
    }

    @Test func testUpsertSkipsUnchangedAndDetectsRankChanges() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        let record = try #require(MirrorItemRecord(dto: movie, libraryID: "lib-movies"))
        let millis: Int64 = 1_000
        let inserted = await database.writeResult { database in
            try MirrorSQL.upsert(record, updatedAt: millis, skipUnchanged: true, in: database)
        }
        #expect(inserted == true)
        let unchanged = await database.writeResult { database in
            try MirrorSQL.upsert(record, updatedAt: millis + 1, skipUnchanged: true, in: database)
        }
        #expect(unchanged == false)
        let rankChanged = await database.writeResult { database in
            let ranked = MirrorItemRecord(dtoRecord: record, resumeRank: 0, nextUpRank: nil)
            return try MirrorSQL.upsert(
                ranked, updatedAt: millis + 2, skipUnchanged: true, in: database
            )
        }
        #expect(rankChanged == true)
    }

    @Test func testSetMetaAndReplaceViewsSkipUnchangedWrites() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let beforeMeta = await database.writeResult { database in
            try Int64.fetchOne(database, sql: "SELECT total_changes()") ?? 0
        }
        await database.setMeta("key", "value")
        let afterInsert = await database.writeResult { database in
            try Int64.fetchOne(database, sql: "SELECT total_changes()") ?? 0
        }
        await database.setMeta("key", "value")
        let afterSameMeta = await database.writeResult { database in
            try Int64.fetchOne(database, sql: "SELECT total_changes()") ?? 0
        }
        #expect((afterInsert ?? 0) > (beforeMeta ?? 0))
        #expect(afterSameMeta == afterInsert)

        let movies = MirrorView(
            id: "lib-movies",
            name: "Movies",
            collectionType: "movies",
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        _ = await database.replaceViews([movies])
        let afterViews = await database.writeResult { database in
            try Int64.fetchOne(database, sql: "SELECT total_changes()") ?? 0
        }
        let unchanged = await database.replaceViews([movies])
        let afterSameViews = await database.writeResult { database in
            try Int64.fetchOne(database, sql: "SELECT total_changes()") ?? 0
        }
        #expect(!unchanged)
        #expect(afterSameViews == afterViews)
    }
}
