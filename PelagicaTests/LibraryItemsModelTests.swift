import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct LibraryItemsModelTests {
    @Test func testWatchFilterMapsToServerFilters() {
        #expect(LibraryItemsModel.WatchFilter.all.itemFilter == nil)
        #expect(LibraryItemsModel.WatchFilter.unwatched.itemFilter == .isUnplayed)
        #expect(LibraryItemsModel.WatchFilter.inProgress.itemFilter == .isUnplayed)
        #expect(LibraryItemsModel.WatchFilter.watched.itemFilter == .isPlayed)
        #expect(LibraryItemsModel.WatchFilter.all.rawValue == "all")
        #expect(LibraryItemsModel.WatchFilter.inProgress.rawValue == "inProgress")
    }

    @Test func testQueryKeyFollowsWatchFilter() {
        let model = LibraryItemsModel(query: .library(id: "lib-1", collectionType: .movies))
        #expect(model.queryKey == "all")
        model.watchFilter = .unwatched
        #expect(model.queryKey == "unwatched")
        model.watchFilter = .inProgress
        #expect(model.queryKey == "inProgress")
        model.watchFilter = .watched
        #expect(model.queryKey == "watched")
    }

    @Test func testReloadWithoutClientClearsState() async {
        let model = LibraryItemsModel(query: .favorites(type: .movie))
        #expect(model.hasMore)
        #expect(model.displayScale == 1)
        #expect(model.prefetchThreshold == 8)
        await model.reload()
        #expect(model.items.isEmpty)
        #expect(!model.isLoadingMore)
        #expect(model.errorMessage == nil)
        model.loadMoreIfNeeded(at: 0)
        #expect(!model.isLoadingMore)
    }

    @Test func testReloadWithUnsyncedMirrorStaysEmpty() async {
        let state = AppState()
        let model = LibraryItemsModel(query: .library(id: "lib-1", collectionType: .movies))
        model.bind(appState: state)
        await model.reload(force: true)
        #expect(model.items.isEmpty)
        #expect(!model.isLoadingMore)
        #expect(model.errorMessage == nil)
    }

    @Test func testSeeAllSeedsHomeQuickItemsAndRequestsNextPage() async throws {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }

        let view = MirrorView(
            id: "lib-1",
            name: "Movies",
            collectionType: "movies",
            itemType: "CollectionFolder",
            sortIndex: 0
        )
        _ = await database.replaceViews([view])
        var records: [MirrorItemRecord] = []
        for index in 1...11 {
            var dto = BaseItemDto(id: "movie-\(index)", name: "Movie \(index)", type: .movie)
            dto.dateCreated = Date(timeIntervalSince1970: Double(1_000 - index))
            records.append(try #require(MirrorItemRecord(dto: dto, libraryID: "lib-1")))
        }
        _ = await database.upsert(records, fetchStartedAt: Date())
        await database.setMeta("library_home_ready_lib-1", "1")

        let queue = LibraryMockQueue()
        queue.enqueue(json: #"{"Items":[{"Id":"movie-12","Name":"Movie 12","Type":"Movie"}],"TotalRecordCount":12}"#)
        LibraryMockURLProtocol.queue = queue
        defer { LibraryMockURLProtocol.queue = nil }

        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [LibraryMockURLProtocol.self]
        let configuration = JellyfinClient.Configuration(
            url: URL(string: "https://pelagica.test")!,
            accessToken: "token",
            client: "PelagicaTests",
            deviceName: "Tests",
            deviceID: "test",
            version: "1.0"
        )
        let state = AppState()
        state.client = JellyfinClient(configuration: configuration, sessionConfiguration: session)
        state.currentUser = UserDto(id: "user-1")
        state.mirror.database = database

        let model = LibraryItemsModel(query: .library(id: "lib-1", collectionType: .movies))
        model.bind(appState: state)
        await model.reload(force: true)

        #expect(model.items.compactMap(\.id) == (1...12).map { "movie-\($0)" })
        let request = try #require(queue.requests.first)
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.first(where: { $0.name == "startIndex" })?.value == "11")
        #expect(query.first(where: { $0.name == "limit" })?.value == "37")
    }
}

private final class LibraryMockQueue: @unchecked Sendable {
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

private class LibraryMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: LibraryMockQueue?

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
