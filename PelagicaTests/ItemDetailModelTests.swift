import Foundation
import IdentifiedCollections
import JellyfinAPI
import Testing
@testable import Pelagica

private final class TrackResponseQueue: @unchecked Sendable {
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

private class TrackURLProtocol: URLProtocol {
    nonisolated(unsafe) static var queue: TrackResponseQueue?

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
struct ItemDetailModelTests {
    private func movie(id: String = "movie-1", userData: UserItemDataDto? = nil) -> BaseItemDto {
        BaseItemDto(id: id, name: "Movie", runTimeTicks: 1000, type: .movie, userData: userData)
    }

    private func episode(
        id: String,
        seriesID: String = "series-1",
        seasonID: String = "season-1",
        season: Int = 1,
        number: Int = 2,
        userData: UserItemDataDto? = nil
    ) -> BaseItemDto {
        BaseItemDto(
            id: id,
            indexNumber: number,
            name: "Episode \(number)",
            parentIndexNumber: season,
            seasonID: seasonID,
            seriesID: seriesID,
            type: .episode,
            userData: userData
        )
    }

    @Test func testMovieWithoutProgress() {
        let model = ItemDetailModel(item: movie())
        #expect(model.playActionTitle == DetailStrings.play)
        #expect(model.playLabel == DetailStrings.play)
        #expect(model.playTarget?.id == "movie-1")
        #expect(model.playProgress == nil)
        #expect(model.playSubtitle == nil)
        #expect(!model.showsPlayFromStartButton)
        #expect(!model.hasProgress)
        #expect(!model.shouldShowBothWatchActions)
        #expect(!model.isPlayed)
        #expect(model.watchActionIcon == "checkmark.circle")
        #expect(model.watchActionTitle == DetailStrings.markWatched)
        #expect(model.shouldShowFavoriteButton)
        #expect(model.favoriteActionIcon == "heart")
        #expect(model.favoriteActionTitle == DetailStrings.addFavorite)
    }

    @Test func testMovieWithProgressAndFavorite() {
        let userData = UserItemDataDto(isFavorite: true, key: "movie-1", playbackPositionTicks: 250)
        let model = ItemDetailModel(item: movie(userData: userData))
        #expect(model.playActionTitle == DetailStrings.resume)
        #expect(model.playLabel == DetailStrings.resume)
        #expect(model.showsPlayFromStartButton)
        #expect(model.hasProgress)
        #expect(model.shouldShowBothWatchActions)
        #expect(model.playProgress == 0.25)
        #expect(model.playSubtitle != nil)
        #expect(model.isFavorite)
        #expect(model.favoriteActionIcon == "heart.fill")
        #expect(model.favoriteActionTitle == DetailStrings.removeFavorite)
    }

    @Test func testWatchedMovieUsesUnwatchAction() {
        let userData = UserItemDataDto(isPlayed: true, key: "movie-1", playbackPositionTicks: 250)
        let model = ItemDetailModel(item: movie(userData: userData))
        #expect(model.isPlayed)
        #expect(!model.hasProgress)
        #expect(model.playActionTitle == DetailStrings.play)
        #expect(model.playProgress == nil)
        #expect(model.watchActionIcon == "checkmark.circle.fill")
        #expect(model.watchActionTitle == DetailStrings.markUnwatched)
    }

    @Test func testSeriesPlaysNextEpisode() {
        let next = episode(id: "ep-2", userData: UserItemDataDto(key: "ep-2", playbackPositionTicks: 500))
        let model = ItemDetailModel(item: BaseItemDto(id: "series-1", name: "Series", type: .series))
        model.nextEpisode = next
        model.selectedSeasonID = "season-1"
        model.seasons = [
            BaseItemDto(id: "season-1", type: .season),
            BaseItemDto(id: "season-2", type: .season)
        ]
        model.episodes = IdentifiedArray(validItems: [episode(id: "ep-2")])

        #expect(model.playTarget?.id == "ep-2")
        #expect(model.playActionTitle == DetailStrings.resume)
        #expect(model.playLabel == "\(DetailStrings.resume) \(next.detailEpisodeLabel ?? "")")

        model.play()
        #expect(model.playbackTarget?.item.id == "ep-2")
        #expect(model.playbackTarget?.startTicks == 500)
        #expect(model.rowFocusEpisodeID == "ep-2")

        let otherSeason = episode(id: "ep-3", seasonID: "season-2", userData: UserItemDataDto(key: "ep-3"))
        model.startPlayback(for: otherSeason)
        #expect(model.selectedSeasonID == "season-2")
        #expect(model.playbackTarget?.item.id == "ep-3")
        #expect(model.playbackTarget?.startTicks == 0)

        model.nextEpisode = next
        model.playFromStart()
        #expect(model.playbackTarget?.startTicks == 0)
    }

    @Test func testSeasonPlaysFirstUnwatchedEpisode() {
        let watched = episode(id: "ep-1", userData: UserItemDataDto(isPlayed: true, key: "ep-1"))
        let unwatched = episode(id: "ep-2", userData: UserItemDataDto(key: "ep-2", playbackPositionTicks: 100))
        let model = ItemDetailModel(item: BaseItemDto(id: "season-1", name: "Season 1", type: .season))
        model.episodes = IdentifiedArray(validItems: [watched, unwatched])

        #expect(model.playTarget?.id == "ep-2")
        #expect(model.playActionTitle == DetailStrings.resume)

        model.episodes = IdentifiedArray(validItems: [watched])
        #expect(model.playTarget?.id == "ep-1")
        #expect(model.playActionTitle == DetailStrings.play)

        model.episodes.removeAll()
        #expect(model.playTarget?.id == "season-1")
    }

    @Test func testNextBoxSetItemPrefersInProgress() {
        let played = BaseItemDto(id: "played", type: .movie, userData: UserItemDataDto(isPlayed: true, key: "played"))
        let inProgress = BaseItemDto(
            id: "progress",
            type: .movie,
            userData: UserItemDataDto(key: "progress", playbackPositionTicks: 50)
        )
        let unwatched = BaseItemDto(id: "unwatched", type: .movie)
        let model = ItemDetailModel(item: BaseItemDto(id: "box-1", name: "Box", type: .boxSet))
        model.boxSetItems = IdentifiedArray(validItems: [played, unwatched, inProgress])

        #expect(model.playTarget?.id == "progress")
        #expect(model.playActionTitle == DetailStrings.resume)
    }

    @Test func testFavoriteStateForTargets() {
        let model = ItemDetailModel(item: movie())
        let other = BaseItemDto(
            id: "other",
            type: .movie,
            userData: UserItemDataDto(isFavorite: true, key: "other")
        )
        #expect(model.isFavorite(for: other))
        model.favoriteOverrides["other"] = false
        #expect(!model.isFavorite(for: other))

        let unknown = BaseItemDto(type: .movie)
        #expect(!model.isFavorite(for: unknown))
        #expect(!model.isUpdatingFavorite(itemID: nil))
        #expect(!model.isUpdatingPlayed(itemID: nil))

        model.updatingFavoriteIDs.insert("other")
        #expect(model.isUpdatingFavorite(itemID: "other"))
        #expect(!model.isUpdatingPlayed(itemID: "other"))

        model.updatingPlayedIDs.insert("movie-1")
        #expect(model.isUpdatingWatchStatus)
        #expect(model.isUpdatingPlayed(itemID: "movie-1"))
    }

    @Test func testTrackTargetAndInlineTracksDoNotFetch() {
        let next = episode(id: "ep-2")
        let series = BaseItemDto(id: "series-1", name: "Series", type: .series)
        let model = ItemDetailModel(item: series)
        #expect(model.trackTarget(for: series) == nil)
        model.nextEpisode = next
        #expect(model.trackTarget(for: series)?.id == "ep-2")
        #expect(model.trackTarget(for: next)?.id == "ep-2")

        model.applyTracksIfAvailable(for: next)
        #expect(!model.tracksLoaded)
        #expect(model.trackItemID == "ep-2")
        #expect(model.versions.isEmpty)

        var loaded = next
        loaded.mediaSources = [MediaSourceInfo(id: "source-1")]
        model.applyTracksIfAvailable(for: loaded)
        #expect(model.tracksLoaded)
        #expect(model.versions.map(\.id) == ["source-1"])
    }

    @Test func testLoadTracksUsesMediaSourcesEndpoint() async throws {
        let queue = TrackResponseQueue()
        queue.enqueue(json: """
            [
              {
                "Id": "source-1", "Name": "1080p", "Container": "mkv",
                "MediaStreams": [
                  {"Type": "Video", "Index": 0, "Codec": "h264", "Width": 1920, "Height": 1080},
                  {"Type": "Audio", "Index": 1, "Codec": "aac", "Channels": 2, "Language": "eng"}
                ]
              },
              {
                "Id": "source-2", "Name": "4K", "Container": "mkv",
                "MediaStreams": [
                  {"Type": "Video", "Index": 0, "Codec": "hevc", "Width": 3840, "Height": 2160},
                  {"Type": "Audio", "Index": 1, "Codec": "eac3", "Channels": 6, "Language": "eng"}
                ]
              }
            ]
            """)
        TrackURLProtocol.queue = queue
        defer { TrackURLProtocol.queue = nil }

        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [TrackURLProtocol.self]
        let configuration = JellyfinClient.Configuration(
            url: URL(string: "https://pelagica.test")!,
            accessToken: "token-1",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        )
        let state = AppState()
        state.client = JellyfinClient(configuration: configuration, sessionConfiguration: sessionConfiguration)
        state.currentUser = UserDto(id: UUID().uuidString)

        let model = ItemDetailModel(item: movie())
        model.bind(appState: state)
        await model.loadTracks(for: model.item)

        #expect(model.tracksLoaded)
        #expect(model.versions.map(\.id) == ["source-1", "source-2"])
        #expect(model.selectedVersionID == "source-1")
        #expect(model.versionLabels.count == 2)
        let request = try #require(queue.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.path == "/Items/movie-1/MediaSources")
    }

    @Test func testActionsWithoutClientDoNothing() async {
        let model = ItemDetailModel(item: movie())
        await model.toggleFavorite(for: model.item)
        #expect(!model.isFavorite)
        #expect(model.favoriteActionErrorMessage == nil)

        await model.setPlayed(model.item, played: true)
        #expect(model.watchActionErrorMessage == nil)
        #expect(!model.isPlayed)
        #expect(model.playbackTarget == nil)
    }
}
