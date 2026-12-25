import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

private nonisolated struct PragmaSnapshot: Sendable {
    let tempStore: Int
    let cacheSize: Int
    let synchronous: Int
    let journalSizeLimit: Int
    let mmapSize: Int
}

private nonisolated func readPragmas(_ database: Database) throws -> PragmaSnapshot {
    func value(_ pragma: String) throws -> Int {
        try Int.fetchOne(database, sql: "PRAGMA \(pragma)") ?? -1
    }
    return PragmaSnapshot(
        tempStore: try value("temp_store"),
        cacheSize: try value("cache_size"),
        synchronous: try value("synchronous"),
        journalSizeLimit: try value("journal_size_limit"),
        mmapSize: try value("mmap_size")
    )
}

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

    @Test func testHomeQuickItemsOnlyBeforeFullSync() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let view = MirrorView(
            id: "lib-movies",
            name: "Movies",
            collectionType: "movies",
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        _ = await database.replaceViews([view])
        var records: [MirrorItemRecord] = []
        for index in 1...12 {
            var dto = BaseItemDto(id: "movie-\(index)", name: "Movie \(index)", type: .movie)
            dto.dateCreated = Date(timeIntervalSince1970: Double(100 - index))
            records.append(try #require(MirrorItemRecord(dto: dto, libraryID: "lib-movies")))
        }
        _ = await database.upsert(records, fetchStartedAt: Date())
        await database.setMeta("library_home_ready_lib-movies", "1")

        let quick = await database.homeQuickItems(libraryID: "lib-movies", collectionType: "movies")
        #expect(quick?.compactMap(\.id) == (1...11).map { "movie-\($0)" })

        await database.setMeta("library_synced_lib-movies", "1")
        let synced = await database.homeQuickItems(libraryID: "lib-movies", collectionType: "movies")
        #expect(synced == nil)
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

        // A WebSocket echo inside the local-write window must not overwrite local progress.
        let touched = await database.applyUserData([
            UserItemDataDto(key: "movie-1", playbackPositionTicks: 240)
        ])
        #expect(touched.isEmpty)

        let pending = await database.pendingLocalWriteIDs()
        #expect(pending.contains("movie-1"))

        let item = await database.item(id: "movie-1")
        #expect(item?.id == "movie-1")
        #expect(item?.userData?.playbackPositionTicks == 120)

        let parents = await database.parentIDs(for: ["movie-1"])
        #expect(parents.isEmpty)
        let ids = await database.libraryIDs(for: ["movie-1"])
        #expect(ids["movie-1"] == "lib-movies")
    }

    @Test func testLibraryStatsCountsAndFindsNewestDate() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        var oldDTO = BaseItemDto(id: "movie-1", name: "Old", type: .movie)
        oldDTO.dateCreated = Date(timeIntervalSince1970: 100)
        var newDTO = BaseItemDto(id: "movie-2", name: "New", type: .movie)
        newDTO.dateCreated = Date(timeIntervalSince1970: 300)
        var otherDTO = BaseItemDto(id: "movie-3", name: "Other", type: .movie)
        otherDTO.dateCreated = Date(timeIntervalSince1970: 900)
        let old = try #require(MirrorItemRecord(dto: oldDTO, libraryID: "lib-movies"))
        let new = try #require(MirrorItemRecord(dto: newDTO, libraryID: "lib-movies"))
        let other = try #require(MirrorItemRecord(dto: otherDTO, libraryID: "lib-other"))
        _ = await database.upsert([old], fetchStartedAt: Date(timeIntervalSince1970: 100))
        _ = await database.upsert([new], fetchStartedAt: Date(timeIntervalSince1970: 300))
        _ = await database.upsert([other], fetchStartedAt: Date(timeIntervalSince1970: 900))
        let stats = await database.libraryStats(libraryID: "lib-movies", itemTypes: ["Movie"])
        #expect(stats.count == 2)
        #expect(stats.newest == 300)
        let empty = await database.libraryStats(libraryID: "lib-movies", itemTypes: ["Episode"])
        #expect(empty.count == 0)
        #expect(empty.newest == nil)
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

    @Test func testSqlitePragmasApplyToWriterAndReader() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let writer = await database.writeResult { database in
            try readPragmas(database)
        }
        let reader = await database.read({ database in
            try readPragmas(database)
        }, fallback: nil)
        let writerValues = try #require(writer)
        let readerValues = try #require(reader)
        for values in [writerValues, readerValues] {
            #expect(values.tempStore == 2)
            #expect(values.cacheSize == MirrorSchema.cacheSizeKiB)
            #expect(values.synchronous == 1)
            #expect(values.journalSizeLimit == MirrorSchema.journalSizeLimit)
            #expect(values.mmapSize > 0, "mmap_size=\(values.mmapSize)")
        }
    }

    @Test func testWALCheckpointSkipsBelowThresholdAndRunsAbove() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let value = String(repeating: "x", count: 8_192)
        await database.setMeta("key", value)
        let skipped = await database.checkpointIfWALExceedsLimit(
            threshold: Int64(MirrorSchema.walCheckpointThreshold)
        )
        #expect(!skipped)

        let ran = await database.checkpointIfWALExceedsLimit(threshold: 1)
        #expect(ran)
        let stored = await database.meta("key")
        #expect(stored == value)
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
