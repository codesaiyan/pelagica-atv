import Clocks
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private final class CoordinatorMockQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [(Int, Data)] = []
    private var recorded: [URLRequest] = []

    func enqueue(json: String) {
        lock.lock()
        defer { lock.unlock() }
        responses.append((200, Data(json.utf8)))
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func nextResponse(for request: URLRequest) -> (Int, Data) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        guard !responses.isEmpty else { return (404, Data()) }
        return responses.removeFirst()
    }
}

private class CoordinatorMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: CoordinatorMockQueue?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let queue = Self.queue else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (status, data) = queue.nextResponse(for: request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://pelagica.test")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
@Suite(.serialized)
struct MirrorCoordinatorTimerTests {
    private struct Fixture {
        let coordinator: MirrorCoordinator
        let database: MirrorDatabase
        let profileID: UUID
    }

    private func makeFixture(clock: any Clock<Duration>, queue: CoordinatorMockQueue) async throws -> Fixture {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        CoordinatorMockURLProtocol.queue = queue
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [CoordinatorMockURLProtocol.self]
        let client = JellyfinClient(
            configuration: .init(
                url: try #require(URL(string: "https://pelagica.test")),
                accessToken: "token-1",
                client: "Pelagica tvOS",
                deviceName: "Apple TV",
                deviceID: "test-device",
                version: "1.0"
            ),
            sessionConfiguration: session
        )
        let coordinator = MirrorCoordinator(clock: clock)
        coordinator.database = database
        coordinator.activeProfile = Profile(
            id: profileID,
            serverURL: try #require(URL(string: "https://pelagica.test")),
            serverName: "Test",
            userID: "user-1",
            userName: "User",
            imageTag: nil
        )
        coordinator.activeClient = client
        coordinator.activeUser = UserDto(id: "user-1", name: "User")
        return Fixture(coordinator: coordinator, database: database, profileID: profileID)
    }

    private func markWarm(_ database: MirrorDatabase) async {
        let now = String(Date().timeIntervalSince1970)
        for key in [
            "last_full_sync", "last_progress_sync", "last_delta_sync",
            "last_reconcile_sync", "last_favorites_sync", "last_user_state_sync"
        ] {
            await database.setMeta(key, now)
        }
    }

    private func finish(_ fixture: Fixture) async {
        fixture.coordinator.stop()
        await fixture.coordinator.lifecycleTask?.value
        CoordinatorMockURLProtocol.queue = nil
        MirrorDatabase.removeFiles(profileID: fixture.profileID)
    }

    @Test func nextUpCooldownRunsNetworkRefreshAfterDelay() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[]}"#)
        let fixture = try await makeFixture(clock: clock, queue: queue)

        fixture.coordinator.requestNextUpRefresh()
        await clock.advance(by: .milliseconds(1499))
        await Task.yield()
        #expect(queue.requests.isEmpty)
        let before = await fixture.database.meta("last_progress_sync")
        #expect(before == nil)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { await fixture.database.meta("last_progress_sync") != nil })
        #expect(queue.requests.count == 2)
        await finish(fixture)
    }

    @Test func watchChangeSchedulesOneConnectedRefresh() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[]}"#)
        let fixture = try await makeFixture(clock: clock, queue: queue)
        fixture.coordinator.isSocketConnected = { true }

        fixture.coordinator.requestNextUpRefresh()
        await clock.advance(by: .milliseconds(1_499))
        await Task.yield()
        #expect(queue.requests.isEmpty)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { await fixture.database.meta("last_progress_sync") != nil })
        #expect(queue.requests.count == 2)
        #expect(!fixture.coordinator.progressDirty)
        await finish(fixture)
    }

    @Test func favoriteOnlyUserDataEventDoesNotRefreshProgress() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        let fixture = try await makeFixture(clock: clock, queue: queue)
        let movie = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        ))
        _ = await fixture.database.upsert([movie], fetchStartedAt: Date())
        fixture.coordinator.isSocketConnected = { true }

        fixture.coordinator.handleUserDataChanged([
            UserItemDataDto(isFavorite: true, key: "movie-1")
        ])
        #expect(await eventually { fixture.coordinator.eventTasks.isEmpty })
        await clock.advance(by: .milliseconds(1_500))
        #expect(queue.requests.isEmpty)
        #expect(!fixture.coordinator.progressDirty)
        await finish(fixture)
    }

    @Test func watchUserDataEventRefreshesProgressOnce() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[]}"#)
        let fixture = try await makeFixture(clock: clock, queue: queue)
        let movie = try #require(MirrorItemRecord(
            dto: BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        ))
        _ = await fixture.database.upsert([movie], fetchStartedAt: Date())
        fixture.coordinator.isSocketConnected = { true }

        fixture.coordinator.handleUserDataChanged([
            UserItemDataDto(isPlayed: true, key: "movie-1")
        ])
        #expect(await eventually { fixture.coordinator.eventTasks.isEmpty })
        await clock.advance(by: .milliseconds(1_500))
        #expect(await eventually { await fixture.database.meta("last_progress_sync") != nil })
        #expect(queue.requests.count == 2)
        await finish(fixture)
    }

    @Test func launchCatchUpKeepsDeltaCursor() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        let fixture = try await makeFixture(clock: clock, queue: queue)
        await markWarm(fixture.database)
        await fixture.database.setMeta("last_views_sync", "1")

        await fixture.coordinator.forceCatchUp(includeLibraries: true)
        for key in [
            "last_views_sync", "last_reconcile_sync", "last_progress_sync",
            "last_favorites_sync", "last_user_state_sync"
        ] {
            #expect(await fixture.database.meta(key) == nil)
        }
        #expect(await fixture.database.meta("last_delta_sync") != nil)
        await finish(fixture)
    }

    @Test func reconnectCatchUpLeavesLibraryStamps() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        let fixture = try await makeFixture(clock: clock, queue: queue)
        await markWarm(fixture.database)
        await fixture.database.setMeta("last_views_sync", "1")

        await fixture.coordinator.forceCatchUp(includeLibraries: false)
        for key in ["last_progress_sync", "last_favorites_sync", "last_user_state_sync"] {
            #expect(await fixture.database.meta(key) == nil)
        }
        for key in ["last_views_sync", "last_reconcile_sync", "last_delta_sync"] {
            #expect(await fixture.database.meta(key) != nil)
        }
        await finish(fixture)
    }

    @Test func viewRefreshWaitsForSyncThenStartsRefresh() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        let fixture = try await makeFixture(clock: clock, queue: queue)
        await fixture.database.setMeta("last_views_sync", "1")
        await markWarm(fixture.database)

        fixture.coordinator.setSyncing(true)
        fixture.coordinator.scheduleViewsRefresh()
        await clock.advance(by: .seconds(2))
        await Task.yield()
        let stillSet = await fixture.database.meta("last_views_sync")
        #expect(stillSet == "1")

        fixture.coordinator.setSyncing(false)
        await clock.advance(by: .milliseconds(500))
        #expect(await eventually { await fixture.database.meta("last_views_sync") == nil })
        #expect(await eventually { fixture.coordinator.syncTask != nil })
        await finish(fixture)
    }

    @Test func coldSliceContinuationStartsRefreshAfterDelay() async throws {
        let clock = TestClock()
        let queue = CoordinatorMockQueue()
        let fixture = try await makeFixture(clock: clock, queue: queue)
        await markWarm(fixture.database)

        fixture.coordinator.scheduleColdContinuation()
        await clock.advance(by: .seconds(9))
        await Task.yield()
        #expect(fixture.coordinator.syncTask == nil)
        #expect(fixture.coordinator.coldContinuationTask != nil)

        await clock.advance(by: .seconds(1))
        #expect(await eventually { fixture.coordinator.syncTask != nil })
        #expect(fixture.coordinator.coldContinuationTask == nil)
        await finish(fixture)
    }

    private func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<200 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }
}
