import Clocks
import Foundation
import Testing
@testable import Pelagica

private final class QuickConnectMockQueue: @unchecked Sendable {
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

private class QuickConnectMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: QuickConnectMockQueue?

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
struct QuickConnectModelTests {
    @Test func pollsEveryTwoSecondsAndStops() async throws {
        let queue = QuickConnectMockQueue()
        queue.enqueue(json: #"{"Code":"1234","Secret":"secret-1"}"#)
        queue.enqueue(json: #"{"Authenticated":false}"#)
        queue.enqueue(json: #"{"Authenticated":false}"#)
        queue.enqueue(json: #"{"Authenticated":false}"#)
        QuickConnectMockURLProtocol.queue = queue
        defer { QuickConnectMockURLProtocol.queue = nil }

        let state = AppState()
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [QuickConnectMockURLProtocol.self]
        state.clientSessionConfiguration = session

        let clock = TestClock()
        let server = DiscoveredServer(
            name: "Test",
            url: try #require(URL(string: "https://pelagica.test"))
        )
        let model = QuickConnectModel(server: server, clock: clock)
        await model.start(appState: state)
        #expect(model.code == "1234")
        #expect(queue.requests.count == 1)

        await clock.advance(by: .milliseconds(1999))
        await Task.yield()
        #expect(queue.requests.count == 1)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { queue.requests.count == 2 })

        await clock.advance(by: .seconds(2))
        #expect(await eventually { queue.requests.count == 3 })

        model.stop()
        await clock.advance(by: .seconds(2))
        await Task.yield()
        #expect(queue.requests.count == 3)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
