import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Mirror cast storage")
struct MirrorCastTests {
    private func makeDatabase() throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        return (database, id)
    }

    private func movie(people: String) throws -> BaseItemDto {
        let json = Data("""
            {
                "Id": "movie-1",
                "Name": "Movie",
                "Type": "Movie",
                "People": \(people)
            }
            """.utf8)
        return try MirrorJSON.decode(json)
    }

    @Test func storedCastLoadsWithItemAndIsRemovedWithIt() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let dto = try movie(people: """
            [{"Id": "person-1", "Name": "Actor", "Role": "Hero", "PrimaryImageTag": "tag-1"}]
            """)
        let record = try #require(MirrorItemRecord(dto: dto))
        #expect(record.cast?.count == 1)
        let storedDTO = try MirrorJSON.decode(record.dto)
        #expect(storedDTO.people == nil)

        _ = await database.upsert([record], fetchStartedAt: Date())
        let item = await database.item(id: "movie-1")
        #expect(item?.people?.count == 1)
        #expect(item?.people?.first?.id == "person-1")
        #expect(item?.people?.first?.name == "Actor")
        #expect(item?.people?.first?.role == "Hero")
        #expect(item?.people?.first?.primaryImageTag == "tag-1")

        _ = await database.removeItems(ids: ["movie-1"])
        let remainingCast = await database.read({ database in
            try Int.fetchOne(database, sql: "SELECT COUNT(*) FROM item_cast") ?? 0
        }, fallback: -1)
        #expect(remainingCast == 0)
    }

    @Test func emptyCastIsMarkedLoadedAndDoesNotRefetch() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let dto = try movie(people: "[]")
        let record = try #require(MirrorItemRecord(dto: dto))
        #expect(record.cast?.isEmpty == true)
        _ = await database.upsert([record], fetchStartedAt: Date())
        let item = await database.item(id: "movie-1")
        #expect(item?.people?.isEmpty == true)
    }

    @Test func missingCastIsNilBeforeEnrichment() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let dto = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        let record = try #require(MirrorItemRecord(dto: dto))
        _ = await database.upsert([record], fetchStartedAt: Date())
        let item = await database.item(id: "movie-1")
        #expect(item?.people == nil)
    }

    @Test func enrichItemStoresMissingRowAndCast() async throws {
        let (database, id) = try makeDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let dto = try movie(people: """
            [{"Id": "person-1", "Name": "Actor", "Role": "Hero", "PrimaryImageTag": "tag-1"}]
            """)
        let enriched = await database.enrichItem(dto, libraryID: "lib-movies")
        #expect(enriched)
        let item = await database.item(id: "movie-1")
        #expect(item?.people?.first?.id == "person-1")
        let libraryIDs = await database.libraryIDs(for: ["movie-1"])
        #expect(libraryIDs["movie-1"] == "lib-movies")
    }
}
