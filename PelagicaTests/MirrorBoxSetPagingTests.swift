import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorBoxSetPagingTests {
    private func makeBoxSetDatabase() async throws -> (MirrorDatabase, UUID) {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        let members = [
            ("m-c", 0),
            ("m-a", 0),
            ("m-e", 1),
            ("m-b", 1),
            ("m-d", 2)
        ]
        let records = try members.map { member in
            try #require(MirrorItemRecord(
                dto: BaseItemDto(id: member.0, name: member.0, type: .movie)
            ))
        }
        _ = await database.upsert(records, fetchStartedAt: Date())
        _ = await database.setCollectionMembers(collectionID: "box", members: members)
        return (database, id)
    }

    @Test func testBoxSetPagingFollowsSortIndexThenID() async throws {
        let (database, id) = try await makeBoxSetDatabase()
        defer { MirrorDatabase.removeFiles(profileID: id) }

        let first = await database.boxSetItems(boxSetID: "box", afterItemID: nil, limit: 2)
        let firstPage = try #require(first)
        #expect(firstPage.items.compactMap(\.id) == ["m-a", "m-c"])
        #expect(firstPage.hasMore)

        let middle = await database.boxSetItems(
            boxSetID: "box",
            afterItemID: firstPage.items.last?.id,
            limit: 2
        )
        let middlePage = try #require(middle)
        #expect(middlePage.items.compactMap(\.id) == ["m-b", "m-e"])
        #expect(middlePage.hasMore)

        let end = await database.boxSetItems(
            boxSetID: "box",
            afterItemID: middlePage.items.last?.id,
            limit: 2
        )
        let endPage = try #require(end)
        #expect(endPage.items.compactMap(\.id) == ["m-d"])
        #expect(!endPage.hasMore)

        let afterEnd = await database.boxSetItems(
            boxSetID: "box",
            afterItemID: endPage.items.last?.id,
            limit: 2
        )
        let emptyPage = try #require(afterEnd)
        #expect(emptyPage.items.isEmpty)
        #expect(!emptyPage.hasMore)
    }
}
