import Clocks
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private final class EngineMockQueue: @unchecked Sendable {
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

private class EngineMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: EngineMockQueue?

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

private actor BoolBox {
    private var value: Bool

    init(_ value: Bool) {
        self.value = value
    }

    func get() -> Bool { value }

    func set(_ newValue: Bool) { value = newValue }
}

private actor ResultFlag {
    private(set) var value = false

    func set(_ newValue: Bool) { value = newValue }
}

private actor CheckCounter {
    private(set) var value = 0

    func bump() { value += 1 }
}

@MainActor
@Suite(.serialized)
struct MirrorSyncEngineClockTests {
    private struct Fixture {
        let engine: MirrorSyncEngine
        let database: MirrorDatabase
        let profileID: UUID
    }

    private func makeFixture(
        clock: any Clock<Duration>,
        queue: EngineMockQueue,
        isPlaying: @escaping @Sendable () async -> Bool = { false }
    ) throws -> Fixture {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        EngineMockURLProtocol.queue = queue
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [EngineMockURLProtocol.self]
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
        let engine = MirrorSyncEngine(
            database: database,
            client: client,
            userID: "user-1",
            isPlaying: isPlaying,
            onNextUpRefresh: {},
            onError: { _ in },
            clock: clock
        )
        return Fixture(engine: engine, database: database, profileID: profileID)
    }

    @Test func waitWhilePlayingSleepsOnClock() async throws {
        let clock = TestClock()
        let playing = BoolBox(true)
        let queue = EngineMockQueue()
        let checks = CheckCounter()
        let fixture = try makeFixture(clock: clock, queue: queue, isPlaying: {
            await checks.bump()
            return await playing.get()
        })
        defer {
            EngineMockURLProtocol.queue = nil
            MirrorDatabase.removeFiles(profileID: fixture.profileID)
        }

        let finished = ResultFlag()
        let task = Task {
            let result = await fixture.engine.waitWhilePlaying()
            await finished.set(result)
        }
        for _ in 0..<100 {
            if await checks.value > 0 { break }
            await Task.yield()
        }
        let checkedPlaying = await checks.value > 0
        #expect(checkedPlaying)
        try? await Task.sleep(for: .milliseconds(10))
        let finishedAtStart = await finished.value
        #expect(!finishedAtStart)

        await clock.advance(by: .milliseconds(499))
        await Task.yield()
        let finishedBeforeSleepEnds = await finished.value
        #expect(!finishedBeforeSleepEnds)
        await playing.set(false)
        await clock.advance(by: .milliseconds(1))
        await task.value
        let finishedAfterRelease = await finished.value
        #expect(finishedAfterRelease)
    }

    @Test func coldPagePauseWaitsBetweenPages() async throws {
        let clock = TestClock()
        let queue = EngineMockQueue()
        queue.enqueue(json: itemsJSON(count: MirrorSyncEngine.coldPageSize))
        queue.enqueue(json: #"{"Items":[]}"#)
        let fixture = try makeFixture(clock: clock, queue: queue)
        defer {
            EngineMockURLProtocol.queue = nil
            MirrorDatabase.removeFiles(profileID: fixture.profileID)
        }
        let view = MirrorView(
            id: "movies-1",
            name: "Movies",
            collectionType: CollectionType.movies.rawValue,
            itemType: "CollectionFolder",
            sortIndex: 0
        )

        let task = Task { await fixture.engine.syncLibrarySlice(view: view, maxPages: 2) }
        let cursorSet = await eventuallyAsync {
            await fixture.database.meta("sync_cursor_movies-1_root") == "200"
        }
        #expect(cursorSet)
        #expect(queue.requests.count == 1)
        // Let the loop register its clock sleep after the cursor write.
        try? await Task.sleep(for: .milliseconds(20))
        await clock.advance(by: .milliseconds(249))
        await Task.yield()
        #expect(queue.requests.count == 1)

        await clock.advance(by: .milliseconds(1))
        let secondPageRequested = await eventually { queue.requests.count == 2 }
        #expect(secondPageRequested)
        if !secondPageRequested {
            task.cancel()
            await clock.advance(by: .seconds(1))
        }
        let result = await task.value
        #expect(result.pagesUsed == 2)
        #expect(result.completed)
        #expect(!result.failed)
    }

    @Test func coldStartWaitsTwoSecondsBeforeFirstRequest() async throws {
        let clock = TestClock()
        let queue = EngineMockQueue()
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[]}"#)
        let fixture = try makeFixture(clock: clock, queue: queue)
        defer {
            EngineMockURLProtocol.queue = nil
            MirrorDatabase.removeFiles(profileID: fixture.profileID)
        }
        await fixture.database.setMeta("last_views_sync", String(Date().timeIntervalSince1970))

        let task = Task { await fixture.engine.runSync() }
        await clock.advance(by: .milliseconds(1999))
        await Task.yield()
        #expect(queue.requests.isEmpty)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { queue.requests.count >= 3 })
        let hasMore = await task.value
        #expect(!hasMore)
    }

    private func itemsJSON(count: Int) -> String {
        let items = (0..<count).map { index in
            #"{"Id":"item-\#(index)","Name":"Item \#(index)","Type":"Movie"}"#
        }.joined(separator: ",")
        return "{\"Items\":[\(items)]}"
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    private func eventuallyAsync(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<200 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }
}
