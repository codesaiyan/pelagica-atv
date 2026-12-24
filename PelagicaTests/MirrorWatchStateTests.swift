import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorWatchStateTests {
    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    private func updatedAt(_ itemID: String, in database: MirrorDatabase) async -> Int64? {
        await database.read({ database in
            try Int64.fetchOne(
                database,
                sql: "SELECT updated_at FROM items WHERE id = ?",
                arguments: [itemID]
            )
        }, fallback: nil)
    }

    @Test func testApplyUserDataSkipsUnchangedRows() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        _ = await database.upsert([movie], fetchStartedAt: Date(timeIntervalSince1970: 1_000))
        let patch = [
            UserItemDataDto(isFavorite: true, key: "movie-1", playbackPositionTicks: 100)
        ]
        let first = await database.applyUserData(patch)
        #expect(first == ["movie-1"])
        let before = await updatedAt("movie-1", in: database)

        let second = await database.applyUserData(patch)
        #expect(second.isEmpty)
        let after = await updatedAt("movie-1", in: database)
        #expect(after == before)
    }

    @Test func testApplyUserDataReportsWatchFieldChanges() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let movie = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "One", type: .movie)
        ))
        _ = await database.upsert([movie], fetchStartedAt: Date(timeIntervalSince1970: 1_000))

        let favorite = await database.applyUserDataResult([
            UserItemDataDto(isFavorite: true, key: "movie-1")
        ])
        #expect(favorite.changedIDs == ["movie-1"])
        #expect(!favorite.watchChanged)

        let watched = await database.applyUserDataResult([
            UserItemDataDto(isPlayed: true, key: "movie-1")
        ])
        #expect(watched.changedIDs == ["movie-1"])
        #expect(watched.watchChanged)
    }

    @Test func testWriteUserStateSkipsUnchangedRowAndKeepsUpdatedAt() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let oldMillis: Int64 = 1_000_000
        let oldDate = Date(timeIntervalSince1970: Double(oldMillis) / 1000)
        var dto = BaseItemDto(id: "movie-1", name: "One", type: .movie)
        dto.userData = UserItemDataDto(
            isPlayed: true,
            itemID: "movie-1",
            key: "movie-1",
            playbackPositionTicks: 1_234
        )
        let stateDTO = dto
        let record = try #require(MirrorItemRecord(dto: stateDTO))
        _ = await database.upsert([record], fetchStartedAt: oldDate)
        let before = await updatedAt("movie-1", in: database)
        #expect(before == oldMillis)

        let changed = await database.writeResult { database in
            try writeUserStateChanges(
                UserStateWriteRequest(
                    dtos: [stateDTO],
                    resume: [],
                    sinceMillis: 2_000_000,
                    nowMillis: 5_000_000,
                    skip: []
                ),
                in: database
            )
        }
        #expect(changed == [])
        let after = await updatedAt("movie-1", in: database)
        #expect(after == oldMillis)
    }
}
