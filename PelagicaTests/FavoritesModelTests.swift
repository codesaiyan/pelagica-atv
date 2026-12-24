import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct FavoritesModelTests {
    @Test func favoritesReloadAfterMirrorChange() async throws {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }

        var firstDTO = BaseItemDto(id: "movie-1", name: "One", type: .movie)
        firstDTO.userData = UserItemDataDto(
            isFavorite: true, itemID: "movie-1", key: "movie-1"
        )
        let first = try #require(MirrorItemRecord(dto: firstDTO))
        let second = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-2", name: "Two", type: .movie)
        ))
        _ = await database.upsert([first, second], fetchStartedAt: Date())
        await database.setMeta("last_favorites_sync", "1")

        let state = AppState()
        state.client = state.makeClient(
            url: try #require(URL(string: "https://example.test")),
            accessToken: "token"
        )
        state.mirror.database = database
        let model = FavoritesModel()
        model.bind(appState: state)
        await model.load()
        #expect(model.movies.compactMap(\.id) == ["movie-1"])

        let changed = await database.applyUserData([
            UserItemDataDto(isFavorite: false, key: "movie-1"),
            UserItemDataDto(isFavorite: true, key: "movie-2")
        ])
        #expect(changed == ["movie-1", "movie-2"])

        await model.load()
        #expect(model.movies.compactMap(\.id) == ["movie-2"])
    }
}
