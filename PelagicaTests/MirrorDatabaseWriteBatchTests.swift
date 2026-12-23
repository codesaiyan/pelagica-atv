import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorDatabaseWriteBatchTests {
    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    private func favoriteFlags(in database: MirrorDatabase) async -> [String] {
        await database.read({ database in
            try String.fetchAll(
                database,
                sql: "SELECT id || ':' || is_favorite FROM items ORDER BY id"
            )
        }, fallback: [])
    }

    private func dtoBlob(for itemID: String, in database: MirrorDatabase) async -> Data? {
        await database.read({ database in
            let row = try Row.fetchOne(
                database,
                sql: "SELECT dto FROM items WHERE id = ?",
                arguments: [itemID]
            )
            return row?["dto"]
        }, fallback: nil)
    }

    @Test func testSetFavoriteIDsBatchAndBoundary() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie1 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        let movie2 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-2", name: "Two", type: .movie)
        ))
        _ = await database.upsert([movie1, movie2], fetchStartedAt: Date())
        await database.markLocalUserData(itemID: "movie-1", isFavorite: true)
        await database.markLocalUserData(itemID: "movie-2", isFavorite: true)
        let future = Date().addingTimeInterval(60)
        _ = await database.setFavoriteIDs(["movie-2", "movie-3"], since: future)
        let flags = await favoriteFlags(in: database)
        #expect(flags == ["movie-1:0", "movie-2:1"])

        let movie3 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-3", name: "Three", type: .movie)
        ))
        _ = await database.upsert([movie3], fetchStartedAt: Date())
        _ = await database.setFavoriteIDs(["movie-2", "movie-3"], since: future)
        let updated = await favoriteFlags(in: database)
        #expect(updated == ["movie-1:0", "movie-2:1", "movie-3:1"])

        _ = await database.setFavoriteIDs(["movie-1"], since: Date(timeIntervalSince1970: 0))
        let boundary = await favoriteFlags(in: database)
        #expect(boundary == ["movie-1:0", "movie-2:1", "movie-3:1"])
    }

    @Test func testApplyUserDataMergesBatch() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie1 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        let movie2 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-2", name: "Two", type: .movie)
        ))
        _ = await database.upsert([movie1, movie2], fetchStartedAt: Date())
        let touched = await database.applyUserData([
            UserItemDataDto(isFavorite: true, key: "movie-1", playbackPositionTicks: 100),
            UserItemDataDto(isPlayed: true, key: "movie-2"),
            UserItemDataDto(key: "movie-1", playbackPositionTicks: 200),
            UserItemDataDto(isFavorite: true, key: "missing")
        ])
        #expect(touched == ["movie-1", "movie-2"])
        let item1 = await database.item(id: "movie-1")
        #expect(item1?.userData?.isFavorite == true)
        #expect(item1?.userData?.playbackPositionTicks == 200)
        let item2 = await database.item(id: "movie-2")
        #expect(item2?.userData?.isPlayed == true)
    }

    @Test func testWriteUserStateBatchesAndHonorsSince() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let oldMillis: Int64 = 1_000_000
        let sinceMillis: Int64 = 2_000_000
        let nowMillis: Int64 = 5_000_000
        let oldDate = Date(timeIntervalSince1970: Double(oldMillis) / 1000)
        let movie1 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        _ = await database.upsert([movie1], fetchStartedAt: oldDate)

        var playedDTO = BaseItemDto(id: "movie-1", name: "One", type: .movie)
        playedDTO.userData = UserItemDataDto(
            isPlayed: true, itemID: "movie-1", key: "movie-1"
        )
        let played = playedDTO
        var insertedDTO = BaseItemDto(id: "movie-2", name: "Two", type: .movie)
        insertedDTO.userData = UserItemDataDto(
            isPlayed: true, itemID: "movie-2", key: "movie-2"
        )
        let inserted = insertedDTO
        let skippedNew = BaseItemDto(id: "movie-3", name: "Three", type: .movie)
        let changed = await database.writeResult { database in
            try writeUserStateChanges(
                UserStateWriteRequest(
                    dtos: [played, skippedNew],
                    resume: [inserted],
                    sinceMillis: sinceMillis,
                    nowMillis: nowMillis,
                    skip: []
                ),
                in: database
            )
        }
        #expect(changed == ["movie-1", "movie-2"])
        let item1 = await database.item(id: "movie-1")
        #expect(item1?.userData?.isPlayed == true)
        let item2 = await database.item(id: "movie-2")
        #expect(item2?.userData?.isPlayed == true)
        let item3 = await database.item(id: "movie-3")
        #expect(item3 == nil)
    }

    @Test func testUserStateSweepSkipsDTOAndMetadataRewrite() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let oldMillis: Int64 = 1_000_000
        let oldDate = Date(timeIntervalSince1970: Double(oldMillis) / 1000)
        var originalDTO = BaseItemDto(id: "movie-1", name: "Original Name", type: .movie)
        originalDTO.overview = "Original overview"
        let original = try #require(MirrorItemRecord(dto: originalDTO))
        _ = await database.upsert([original], fetchStartedAt: oldDate)
        let originalBlob = await dtoBlob(for: "movie-1", in: database)

        var changedDTO = BaseItemDto(id: "movie-1", name: "Server Name", type: .movie)
        changedDTO.overview = "Server overview"
        changedDTO.userData = UserItemDataDto(
            isPlayed: true,
            itemID: "movie-1",
            key: "movie-1",
            playbackPositionTicks: 1_234
        )
        let changedDTOValue = changedDTO
        var insertedDTO = BaseItemDto(id: "movie-2", name: "Resume Item", type: .movie)
        insertedDTO.userData = UserItemDataDto(
            isPlayed: true,
            itemID: "movie-2",
            key: "movie-2"
        )
        let inserted = insertedDTO
        let changed = await database.writeResult { database in
            try writeUserStateChanges(
                UserStateWriteRequest(
                    dtos: [changedDTOValue],
                    resume: [inserted],
                    sinceMillis: 2_000_000,
                    nowMillis: 5_000_000,
                    skip: []
                ),
                in: database
            )
        }
        #expect(changed == ["movie-1", "movie-2"])

        let item1 = await database.item(id: "movie-1")
        #expect(item1?.name == "Original Name")
        #expect(item1?.overview == "Original overview")
        #expect(item1?.userData?.isPlayed == true)
        #expect(item1?.userData?.playbackPositionTicks == 1_234)
        let blobAfter = await dtoBlob(for: "movie-1", in: database)
        #expect(blobAfter == originalBlob)

        let item2 = await database.item(id: "movie-2")
        #expect(item2?.name == "Resume Item")
        #expect(item2?.userData?.isPlayed == true)
    }

    @Test func testWriteUserStateSkipsRowNewerThanSince() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie1 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        _ = await database.upsert([movie1], fetchStartedAt: Date())
        var staleDTO = BaseItemDto(id: "movie-1", name: "One", type: .movie)
        staleDTO.userData = UserItemDataDto(
            isPlayed: false, itemID: "movie-1", key: "movie-1"
        )
        let stale = staleDTO
        let skipped = await database.writeResult { database in
            try writeUserStateChanges(
                UserStateWriteRequest(
                    dtos: [stale],
                    resume: [],
                    sinceMillis: 1,
                    nowMillis: Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)),
                    skip: []
                ),
                in: database
            )
        }
        #expect(skipped == [])
    }

    @Test func testAddSeenIDsBatches() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let ids = (0..<1_000).map { "ep-\($0)" }
        let inserted = await database.addSeenIDs(libraryID: "lib-tv", itemIDs: ids)
        #expect(inserted)
        let seen = await database.seenIDs(libraryID: "lib-tv")
        #expect(seen.count == 1_000)
        #expect(seen.contains("ep-999"))
    }

    @Test func testReplaceResumeClearsStaleRanks() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie1 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        let movie2 = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-2", name: "Two", type: .movie)
        ))
        _ = await database.upsert([movie1, movie2], fetchStartedAt: Date())
        let ranked1 = MirrorItemRecord(dtoRecord: movie1, resumeRank: 0, nextUpRank: nil)
        let ranked2 = MirrorItemRecord(dtoRecord: movie2, resumeRank: 1, nextUpRank: nil)
        _ = await database.replaceResume([ranked1, ranked2], fetchStartedAt: Date())
        _ = await database.replaceResume([ranked2], fetchStartedAt: Date())
        let ranks = await database.read({ database in
            try Row.fetchAll(
                database,
                sql: "SELECT id, resume_rank FROM items ORDER BY id"
            ).map { row -> String in
                let id: String = row["id"]
                let rank: Int? = row["resume_rank"]
                if let rank { return "\(id):\(rank)" }
                return "\(id):nil"
            }
        }, fallback: [])
        #expect(ranks == ["movie-1:nil", "movie-2:0"])
    }
}
