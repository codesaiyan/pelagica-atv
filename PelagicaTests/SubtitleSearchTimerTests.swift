import Clocks
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private final class SubtitleTimerMockQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [(Int, Data)] = []
    private var recorded: [URLRequest] = []

    func enqueue(status: Int = 200, json: String = "") {
        lock.lock()
        defer { lock.unlock() }
        responses.append((status, Data(json.utf8)))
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

private class SubtitleTimerMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: SubtitleTimerMockQueue?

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
@Suite("Subtitle search timers", .serialized)
struct SubtitleSearchTimerTests {
    private let searchJSON = """
    [{"Id":"sub-1","Name":"English","ProviderName":"OpenSubtitles",
      "ThreeLetterISOLanguageName":"eng","Format":"srt","DownloadCount":5,"IsHashMatch":true}]
    """

    private func makeClient() -> JellyfinClient {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [SubtitleTimerMockURLProtocol.self]
        let configuration = JellyfinClient.Configuration(
            url: URL(string: "https://pelagica.test")!,
            accessToken: "token-1",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        )
        return JellyfinClient(configuration: configuration, sessionConfiguration: sessionConfiguration)
    }

    @Test func searchRetryWaitsOnClock() async throws {
        let clock = TestClock()
        let queue = SubtitleTimerMockQueue()
        queue.enqueue(status: 500)
        queue.enqueue(json: searchJSON)
        SubtitleTimerMockURLProtocol.queue = queue
        defer { SubtitleTimerMockURLProtocol.queue = nil }

        let task = Task {
            try await SubtitleSearchService.search(
                itemID: "item-1",
                client: makeClient(),
                clock: clock
            )
        }
        #expect(await eventually { queue.requests.count == 1 })
        try? await Task.sleep(for: .milliseconds(50))
        await clock.advance(by: .milliseconds(399))
        await Task.yield()
        #expect(queue.requests.count == 1)
        await clock.advance(by: .milliseconds(1))
        let results = try await task.value
        #expect(results.count == 1)
        #expect(queue.requests.count == 2)
    }

    @Test func downloadPollsForAttachedSubtitleOnClock() async {
        let clock = TestClock()
        let queue = SubtitleTimerMockQueue()
        queue.enqueue()
        for _ in 0..<5 { queue.enqueue(json: "{}") }
        SubtitleTimerMockURLProtocol.queue = queue
        defer { SubtitleTimerMockURLProtocol.queue = nil }

        let state = AppState()
        state.client = makeClient()
        state.currentUser = UserDto(id: "user-1")
        let item = BaseItemDto(id: "item-1", type: .movie)
        let session = PlaybackSession(item: item, clock: clock)
        session.appState = state
        let info = RemoteSubtitleInfo(id: "sub-1", name: "English")
        let task = Task { await session.downloadRemoteSubtitle(info) }

        #expect(await eventually { queue.requests.count == 2 })
        try? await Task.sleep(for: .milliseconds(20))
        await clock.advance(by: .milliseconds(599))
        await Task.yield()
        #expect(queue.requests.count == 2)
        await clock.advance(by: .milliseconds(1))
        for expected in 3...6 {
            #expect(await eventually { queue.requests.count == expected })
            guard expected < 6 else { break }
            try? await Task.sleep(for: .milliseconds(20))
            await clock.advance(by: .milliseconds(600))
        }
        await task.value
        #expect(queue.requests.count == 6)
        if case .downloadTimedOut = session.subtitleSearchState {
        } else {
            Issue.record("Expected download timeout after five polls")
        }
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }
}
