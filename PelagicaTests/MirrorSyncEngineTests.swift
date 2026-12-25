import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private struct MirrorSyncFixture {
    let engine: MirrorSyncEngine
    let database: MirrorDatabase
    let profileID: UUID
}

@MainActor
struct MirrorSyncEngineTests {
    private func makeFixture() throws -> MirrorSyncFixture {
        let id = UUID()
        let database = try MirrorDatabase(profileID: id)
        let client = JellyfinClient(configuration: .init(
            url: URL(string: "https://example.test")!,
            accessToken: "token",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        ))
        let engine = MirrorSyncEngine(
            database: database,
            client: client,
            userID: "user-1",
            isPlaying: { false },
            onNextUpRefresh: {},
            onError: { _ in }
        )
        return MirrorSyncFixture(engine: engine, database: database, profileID: id)
    }

    @Test func testRecentUsesStoredTimestamps() async throws {
        let fixture = try makeFixture()
        defer { MirrorDatabase.removeFiles(profileID: fixture.profileID) }

        let missing = await fixture.engine.recent("last_sync", within: 900, now: 1000)
        #expect(!missing)

        await fixture.database.setMeta("last_sync", "100")
        let fresh = await fixture.engine.recent("last_sync", within: 900, now: 500)
        #expect(fresh)
        let boundary = await fixture.engine.recent("last_sync", within: 900, now: 1000)
        #expect(!boundary)

        await fixture.database.setMeta("last_sync", "not-a-number")
        let invalid = await fixture.engine.recent("last_sync", within: 900, now: 1000)
        #expect(!invalid)
    }

    @Test func testLibrarySlicePhaseAndCompletion() async throws {
        let fixture = try makeFixture()
        defer { MirrorDatabase.removeFiles(profileID: fixture.profileID) }
        let engine = fixture.engine
        let database = fixture.database

        let tvLibrary = MirrorView(
            id: "tv-1",
            name: "TV",
            collectionType: CollectionType.tvshows.rawValue,
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        let movies = MirrorView(
            id: "movies-1",
            name: "Movies",
            collectionType: CollectionType.movies.rawValue,
            itemType: "CollectionFolder",
            sortIndex: 1
        )

        let tvRoot = await engine.librarySlicePhase(for: .tvshows, viewID: "tv-1")
        #expect(tvRoot?.phase == "root")
        #expect(tvRoot?.kinds == [.series])
        let tvInitiallyComplete = await engine.coldLibraryComplete(tvLibrary)
        #expect(!tvInitiallyComplete)

        await database.setMeta("library_synced_tv-1", "1")
        let tvDetail = await engine.librarySlicePhase(for: .tvshows, viewID: "tv-1")
        #expect(tvDetail?.phase == "detail")
        #expect(tvDetail?.kinds == [.season, .episode])
        let tvRootComplete = await engine.coldLibraryComplete(tvLibrary)
        #expect(!tvRootComplete)

        await database.setMeta("library_detail_synced_tv-1", "1")
        let tvDone = await engine.librarySlicePhase(for: .tvshows, viewID: "tv-1")
        #expect(tvDone?.phase == nil)
        let tvComplete = await engine.coldLibraryComplete(tvLibrary)
        #expect(tvComplete)

        let movieRoot = await engine.librarySlicePhase(for: .movies, viewID: "movies-1")
        #expect(movieRoot?.phase == "root")
        #expect(movieRoot?.kinds == [.movie])
        let movieInitiallyComplete = await engine.coldLibraryComplete(movies)
        #expect(!movieInitiallyComplete)

        await database.setMeta("library_synced_movies-1", "1")
        let movieDone = await engine.librarySlicePhase(for: .movies, viewID: "movies-1")
        #expect(movieDone?.phase == nil)
        let movieComplete = await engine.coldLibraryComplete(movies)
        #expect(movieComplete)
    }

    @Test func testPlayedStateMatchesCountAndLatestPlayedDate() {
        let date = Date(timeIntervalSince1970: 1_000)
        #expect(MirrorSyncEngine.playedStateMatches(
            localCount: 2, localLatestPlayed: 1_000, serverCount: 2, serverLatestPlayed: date
        ))
        #expect(!MirrorSyncEngine.playedStateMatches(
            localCount: 2, localLatestPlayed: 1_000, serverCount: 3, serverLatestPlayed: date
        ))
        #expect(!MirrorSyncEngine.playedStateMatches(
            localCount: 2, localLatestPlayed: 999, serverCount: 2, serverLatestPlayed: date
        ))
        #expect(MirrorSyncEngine.playedStateMatches(
            localCount: 0, localLatestPlayed: nil, serverCount: 0, serverLatestPlayed: nil
        ))
        #expect(!MirrorSyncEngine.playedStateMatches(
            localCount: 0, localLatestPlayed: nil, serverCount: 0, serverLatestPlayed: date
        ))
    }

    @Test func testSliceParametersUseColdPageSizeAndCursor() async throws {
        let fixture = try makeFixture()
        defer { MirrorDatabase.removeFiles(profileID: fixture.profileID) }
        let engine = fixture.engine

        let movies = MirrorView(
            id: "movies-1",
            name: "Movies",
            collectionType: CollectionType.movies.rawValue,
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        let prepared = await engine.prepareLibrarySlice(view: movies)
        let setup = try #require(prepared)
        #expect(setup.phase == "root")
        #expect(setup.kinds == [.movie])
        #expect(setup.rootKind == .movie)

        let since = await fixture.database.meta("sync_since_rowid_movies-1_root")
        #expect(since == "0")

        let parameters = engine.sliceParameters(viewID: "movies-1", setup: setup, startIndex: 100)
        #expect(parameters.parentID == "movies-1")
        #expect(parameters.startIndex == 100)
        #expect(parameters.limit == MirrorSyncEngine.coldPageSize)
        #expect(parameters.isRecursive == true)
        #expect(parameters.includeItemTypes == [.movie])
        #expect(parameters.sortBy == [.sortName])
        #expect(parameters.sortOrder == [.ascending])
        #expect(parameters.enableUserData == true)
        #expect(parameters.imageTypeLimit == 5)
        #expect(parameters.userID == "user-1")
    }
}
