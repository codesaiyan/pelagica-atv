import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private final class MockResponseQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [(Int, Data)] = []
    private var recorded: [URLRequest] = []

    func enqueue(status: Int = 200, json: String) {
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

private class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: MockResponseQueue?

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
struct ItemActionsTests {
    private func makeClient() -> JellyfinClient {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [MockURLProtocol.self]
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

    @Test func testSetPlayedReturnsUserData() async throws {
        let queue = MockResponseQueue()
        queue.enqueue(json: #"{"Key":"item-1","Played":true}"#)
        MockURLProtocol.queue = queue
        defer { MockURLProtocol.queue = nil }

        let data = try await ItemActions.setPlayed(
            true,
            itemID: "item-1",
            client: makeClient(),
            userID: "user-1"
        )
        #expect(data.key == "item-1")
        #expect(data.isPlayed == true)
        let request = try #require(queue.requests.first)
        #expect(request.url?.path == "/Users/user-1/PlayedItems/item-1")
        #expect(request.httpMethod == "POST")
        #expect(request.url?.query == nil)
    }

    @Test func testSetFavoriteHitsFavoriteEndpoint() async throws {
        let queue = MockResponseQueue()
        queue.enqueue(json: #"{"Key":"item-1","IsFavorite":true}"#)
        MockURLProtocol.queue = queue
        defer { MockURLProtocol.queue = nil }

        try await ItemActions.setFavorite(true, itemID: "item-1", client: makeClient(), userID: "user-1")
        let request = try #require(queue.requests.first)
        #expect(request.url?.path == "/Users/user-1/FavoriteItems/item-1")
        #expect(request.httpMethod == "POST")
        #expect(request.url?.query == nil)
    }

    @Test func testNextEpisodePrefersNextUp() async throws {
        let queue = MockResponseQueue()
        queue.enqueue(json: #"{"Items":[{"Id":"next-up","Name":"Next Up","Type":"Episode"}]}"#)
        MockURLProtocol.queue = queue
        defer { MockURLProtocol.queue = nil }

        let episode = try await ItemActions.nextEpisode(
            seriesID: "series-1",
            client: makeClient(),
            userID: "user-1"
        )
        #expect(episode?.id == "next-up")
        #expect(queue.requests.count == 1)
        #expect(queue.requests.first?.url?.path.contains("NextUp") == true)
    }

    @Test func testNextEpisodeFallsBackToEpisodes() async throws {
        let queue = MockResponseQueue()
        queue.enqueue(json: #"{"Items":[]}"#)
        queue.enqueue(json: #"{"Items":[{"Id":"first-episode","Name":"First","Type":"Episode"}]}"#)
        MockURLProtocol.queue = queue
        defer { MockURLProtocol.queue = nil }

        let episode = try await ItemActions.nextEpisode(
            seriesID: "series-1",
            client: makeClient(),
            userID: "user-1"
        )
        #expect(episode?.id == "first-episode")
        #expect(queue.requests.count == 2)
        #expect(queue.requests.last?.url?.path.contains("Episodes") == true)
    }
}
