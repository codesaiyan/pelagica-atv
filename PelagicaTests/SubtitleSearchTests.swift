import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

private final class SubtitleSearchMockQueue: @unchecked Sendable {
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

private class SubtitleSearchMockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: SubtitleSearchMockQueue?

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
@Suite("Subtitle search", .serialized)
struct SubtitleSearchTests {
    private func makeClient() -> JellyfinClient {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [SubtitleSearchMockURLProtocol.self]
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

    private func stream(
        index: Int,
        language: String? = nil,
        codec: String? = "srt",
        title: String? = nil,
        displayTitle: String? = nil,
        external: Bool? = nil,
        forced: Bool? = nil,
        text: Bool? = true
    ) -> MediaStream {
        MediaStream(
            codec: codec,
            displayTitle: displayTitle,
            index: index,
            isExternal: external,
            isForced: forced,
            isTextSubtitleStream: text,
            language: language,
            title: title,
            type: .subtitle
        )
    }

    // MARK: Pure helpers

    @Test func sortedPutsExactMatchesFirstThenDownloads() {
        let popular = RemoteSubtitleInfo(downloadCount: 50, id: "popular", isHashMatch: false, name: "Popular")
        let exactLow = RemoteSubtitleInfo(downloadCount: 1, id: "exact-low", isHashMatch: true, name: "Exact low")
        let exactHigh = RemoteSubtitleInfo(downloadCount: 9, id: "exact-high", isHashMatch: true, name: "Exact high")
        let unknown = RemoteSubtitleInfo(id: "unknown", name: "Unknown")
        let sorted = SubtitleSearch.sorted([popular, unknown, exactLow, exactHigh])
        #expect(sorted.map(\.id) == ["exact-high", "exact-low", "popular", "unknown"])
    }

    @Test func languageChoicesSplitChinese() {
        let codes = SubtitleSearchLanguages.choices.map(\.code)
        #expect(codes.contains("chi"))
        #expect(codes.contains("zh-tw"))
        #expect(SubtitleSearchLanguages.choices.first { $0.code == "chi" }?.short == "ZH-CN")
        #expect(SubtitleSearchLanguages.choices.first { $0.code == "zh-tw" }?.short == "ZH-TW")
        #expect(SubtitleSearchLanguages.index(of: "zh-tw") == codes.firstIndex(of: "zh-tw"))
        #expect(SubtitleSearchLanguages.index(of: "missing") == 0)
    }

    @Test func languageSeedPrefersArgumentThenDeviceThenEnglish() {
        #expect(SubtitleSearchLanguages.seed(preferred: "spa", locale: Locale(identifier: "en_US")) == "spa")
        #expect(SubtitleSearchLanguages.seed(preferred: nil, locale: Locale(identifier: "de_DE")) == "ger")
        #expect(SubtitleSearchLanguages.seed(preferred: nil, locale: Locale(identifier: "en_US")) == "eng")
    }

    @Test func languageSeedSplitsChineseByScript() {
        #expect(SubtitleSearchLanguages.seed(preferred: nil, locale: Locale(identifier: "zh_Hans_CN")) == "chi")
        #expect(SubtitleSearchLanguages.seed(preferred: nil, locale: Locale(identifier: "zh_Hant_TW")) == "zh-tw")
        #expect(SubtitleSearchLanguages.seed(preferred: nil, locale: Locale(identifier: "zh_Hant_HK")) == "zh-tw")
    }

    @Test func newlyAttachedFindsNewExternalStream() throws {
        let installed = stream(index: 4, language: "eng", title: "English", external: true)
        let embedded = stream(index: 1, language: "eng", external: false)
        let added = stream(index: 5, language: "spa", title: "Spanish", external: true)
        let before = SubtitleStreamMapping.externalSignatures(in: [embedded, installed])
        #expect(before.count == 1)

        let found = try #require(SubtitleStreamMapping.newlyAttached(
            before: before,
            after: [added, installed]
        ))
        #expect(found.index == 5)

        let stillMissing = SubtitleStreamMapping.newlyAttached(
            before: before,
            after: [installed, stream(index: 6, language: "eng", external: false)]
        )
        #expect(stillMissing == nil)
    }

    // MARK: Service

    private let searchJSON = """
    [{"Id":"sub-1","Name":"English","ProviderName":"OpenSubtitles",
      "ThreeLetterISOLanguageName":"eng","Format":"srt","DownloadCount":5,"IsHashMatch":true}]
    """

    @Test func searchHitsRemoteSearchEndpoint() async throws {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue(json: searchJSON)
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        let results = try await SubtitleSearchService.search(
            itemID: "item-1",
            language: "eng",
            client: makeClient()
        )
        #expect(results.count == 1)
        #expect(results.first?.id == "sub-1")
        #expect(results.first?.name == "English")
        #expect(results.first?.providerName == "OpenSubtitles")
        let request = try #require(queue.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.path.contains("/Items/item-1/RemoteSearch/Subtitles/eng") == true)
    }

    @Test func searchRetriesOnceOnFailure() async throws {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue(status: 500)
        queue.enqueue(json: searchJSON)
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        let results = try await SubtitleSearchService.search(
            itemID: "item-1",
            language: "eng",
            client: makeClient(),
            retryDelay: .zero
        )
        #expect(results.count == 1)
        #expect(queue.requests.count == 2)
    }

    @Test func searchFailsAfterSecondAttempt() async {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue(status: 500)
        queue.enqueue(status: 500)
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        var didThrow = false
        do {
            _ = try await SubtitleSearchService.search(
                itemID: "item-1",
                language: "eng",
                client: makeClient(),
                retryDelay: .zero
            )
        } catch {
            didThrow = true
        }
        #expect(didThrow)
        #expect(queue.requests.count == 2)
    }

    @Test func downloadPostsRemoteSubtitle() async throws {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue()
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        try await SubtitleSearchService.download(
            itemID: "item-1",
            subtitleID: "sub-1",
            client: makeClient()
        )
        let request = try #require(queue.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path.contains("/Items/item-1/RemoteSearch/Subtitles/sub-1") == true)
    }

    @Test func deleteSendsDeleteRequest() async throws {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue()
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        try await SubtitleSearchService.delete(itemID: "item-1", index: 4, client: makeClient())
        let request = try #require(queue.requests.first)
        #expect(request.httpMethod == "DELETE")
        #expect(request.url?.path.contains("/Videos/item-1/Subtitles/4") == true)
    }

    @Test func mediaSourcePostsPlaybackInfo() async throws {
        let queue = SubtitleSearchMockQueue()
        queue.enqueue(json: "{}")
        SubtitleSearchMockURLProtocol.queue = queue
        defer { SubtitleSearchMockURLProtocol.queue = nil }

        let source = try await SubtitleSearchService.mediaSource(
            itemID: "item-1",
            mediaSourceID: "source-1",
            userID: "user-1",
            client: makeClient()
        )
        #expect(source == nil)
        let request = try #require(queue.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path.contains("/Items/item-1/PlaybackInfo") == true)
    }

    // MARK: Session

    @Test func adoptRefreshedSubtitlesRemapsSelectionsAndDropsSidecars() {
        let old = [
            stream(index: 1, language: "eng", codec: "pgssub", text: false),
            stream(index: 3, language: "eng", codec: "srt", title: "English"),
            stream(index: 4, language: "spa", codec: "srt", title: "Spanish")
        ]
        let session = PlaybackSession(item: BaseItemDto(id: "item-1", type: .movie))
        session.subtitleStreams = old
        session.selectedSubtitleStreamIndex = 3
        session.selectedSecondarySubtitleStreamIndex = 4
        session.controller.externalSubtitleTrackIDs[URL(string: "https://pelagica.test/old.srt")!] = 7

        let refreshed = [
            stream(index: 1, language: "eng", codec: "pgssub", text: false),
            stream(index: 2, language: "eng", codec: "SRT", title: "English"),
            stream(index: 5, language: "spa", codec: "srt", title: "Spanish")
        ]
        session.adoptRefreshedSubtitles(refreshed, source: MediaSourceInfo(id: "source-1"))
        #expect(session.selectedSubtitleStreamIndex == 2)
        #expect(session.selectedSecondarySubtitleStreamIndex == 5)
        #expect(session.subtitleStreams.map(\.index) == [1, 2, 5])
        #expect(session.controller.externalSubtitleTrackIDs.isEmpty)
        #expect(session.currentMediaSource?.id == "source-1")
    }

    @Test func deletingActiveSubtitleClearsSelectionAndKeepsOthers() {
        let english = stream(index: 1, language: "eng", title: "English")
        let french = stream(index: 4, language: "fre", title: "French", external: true)
        let session = PlaybackSession(item: BaseItemDto(id: "item-1", type: .movie))
        session.subtitleStreams = [english, french]
        session.selectedSubtitleStreamIndex = 4
        session.selectedSecondarySubtitleStreamIndex = 1

        session.clearActiveSubtitleSelection(ifDeleted: 4)
        #expect(session.selectedSubtitleStreamIndex == nil)
        #expect(session.selectedSecondarySubtitleStreamIndex == 1)

        session.adoptRefreshedSubtitles([english], source: nil, removing: 4)
        #expect(session.selectedSubtitleStreamIndex == nil)
        #expect(session.selectedSecondarySubtitleStreamIndex == 1)
        #expect(session.subtitleStreams.map(\.index) == [1])
    }

    @Test func deletePromptStateTransitions() {
        let session = PlaybackSession(item: BaseItemDto(id: "item-1", type: .movie))
        session.requestSubtitleDeletion(streamIndex: 3)
        #expect(session.subtitleDeleteState == .confirm(streamIndex: 3))
        session.dismissSubtitleDeletionPrompt()
        #expect(session.subtitleDeleteState == .hidden)

        session.subtitleDeleteState = .deleting
        session.dismissSubtitleDeletionPrompt()
        #expect(session.subtitleDeleteState == .deleting)
    }
}
