import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Trickplay tile set")
struct TrickplayTileSetTests {
    private func info(
        tileWidth: Int = 10,
        tileHeight: Int = 10,
        count: Int = 240
    ) -> TrickplayInfoDto {
        TrickplayInfoDto(
            height: 180,
            interval: 10_000,
            thumbnailCount: count,
            tileHeight: tileHeight,
            tileWidth: tileWidth,
            width: 320
        )
    }

    @Test func picksClosestWidth() throws {
        let map = ["src": ["160": info(), "320": info(), "640": info()]]
        let set = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(map),
            mediaSourceID: "src",
            targetWidth: 320
        ))
        #expect(set.width == 320)
    }

    @Test func firstThumbnailIsTopLeftCell() throws {
        let set = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info()]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        let tile = try #require(set.tile(forSeconds: 0))
        #expect(tile.tileIndex == 0)
        #expect(tile.crop == CGRect(x: 0, y: 0, width: 320, height: 180))
    }

    @Test func thumbnailIndexMapsToRightCellAndTile() throws {
        let set = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info()]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        // 10 s interval, 10x10 tile = 100 thumbnails per sprite.
        let second = try #require(set.tile(forSeconds: 1005))
        #expect(second.tileIndex == 1)
        #expect(second.crop == CGRect(x: 0, y: 0, width: 320, height: 180))
        let wrapped = try #require(set.tile(forSeconds: 15))
        #expect(wrapped.tileIndex == 0)
        #expect(wrapped.crop == CGRect(x: 320, y: 0, width: 320, height: 180))
        let rowTwo = try #require(set.tile(forSeconds: 115))
        #expect(rowTwo.crop == CGRect(x: 320, y: 180, width: 320, height: 180))
    }

    @Test func clampsToLastThumbnailAndRejectsMissingRendition() throws {
        let set = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info(count: 5)]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        let tile = try #require(set.tile(forSeconds: 99_999))
        #expect(tile.tileIndex == 0)
        #expect(TrickplayTileSet(trickplay: nil, mediaSourceID: "s", targetWidth: 320) == nil)
        #expect(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": [:]]),
            mediaSourceID: "s",
            targetWidth: 320
        ) == nil)
    }

    @Test func partialLastSpriteStillCounts() throws {
        let two = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info(count: 200)]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        let one = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info(count: 1)]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        #expect(two.tileCount == 2)
        #expect(one.tileCount == 1)
    }

    @Test func tileOrderStartsAtPlayheadThenGoesOutward() throws {
        let set = try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info(count: 600)]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
        #expect(set.tileOrder(nearestTo: 2500) == [2, 3, 1, 4, 0, 5])
        #expect(set.tileOrder(nearestTo: 0) == [0, 1, 2, 3, 4, 5])
        #expect(set.tileOrder(nearestTo: 1_000_000) == [5, 4, 3, 2, 1, 0])
    }
}

@Suite("Trickplay scrub source")
@MainActor
struct TrickplayScrubSourceTests {
    private func tileSet() throws -> TrickplayTileSet {
        let info = TrickplayInfoDto(
            height: 180,
            interval: 10_000,
            thumbnailCount: 100,
            tileHeight: 10,
            tileWidth: 10,
            width: 320
        )
        return try #require(TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(["s": ["320": info]]),
            mediaSourceID: "s",
            targetWidth: 320
        ))
    }

    @Test func serverSourceOnlyWhenPreferredAndTilesExist() throws {
        let tiles = try tileSet()
        #expect(PlaybackSession.shouldUseServerTrickplay(preferServer: true, tileSet: tiles))
        #expect(!PlaybackSession.shouldUseServerTrickplay(preferServer: true, tileSet: nil))
        #expect(!PlaybackSession.shouldUseServerTrickplay(preferServer: false, tileSet: tiles))
        #expect(!PlaybackSession.shouldUseServerTrickplay(preferServer: false, tileSet: nil))
    }

    @Test func fetchOnlyWhenScrubUsesMissingServerTrickplay() {
        #expect(PlaybackSession.shouldFetchTrickplay(
            showScrubPreview: true, preferServer: true, hasTrickplay: false
        ))
        #expect(!PlaybackSession.shouldFetchTrickplay(
            showScrubPreview: false, preferServer: true, hasTrickplay: false
        ))
        #expect(!PlaybackSession.shouldFetchTrickplay(
            showScrubPreview: true, preferServer: false, hasTrickplay: false
        ))
        #expect(!PlaybackSession.shouldFetchTrickplay(
            showScrubPreview: true, preferServer: true, hasTrickplay: true
        ))
    }

    @Test func tileURLUsesBothTokenNames() throws {
        let base = try #require(URL(string: "https://jf.example/jellyfin"))
        let client = JellyfinClient(
            configuration: .init(
                url: base,
                accessToken: "tok",
                client: "PelagicaTests",
                deviceName: "Tests",
                deviceID: "test",
                version: "1"
            ),
            sessionConfiguration: .default
        )
        let url = try #require(PlaybackSession.trickplayTileURL(
            itemID: "abc",
            width: 320,
            tileIndex: 4,
            client: client
        ))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path == "/jellyfin/Videos/abc/Trickplay/320/4.jpg")
        #expect(items.contains(URLQueryItem(name: "api_key", value: "tok")))
        #expect(items.contains(URLQueryItem(name: "ApiKey", value: "tok")))
    }
}

@Suite("Playback preferences")
@MainActor
struct PlaybackPreferencesTests {
    @Test func defaultsShowScrubPreviewAndPreferServerTrickplay() throws {
        let suite = "test.playbackPreferences.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = PlaybackPreferences(defaults: defaults)
        #expect(prefs.showScrubPreview)
        #expect(prefs.preferServerTrickplay)
    }

    @Test func togglesPersistInTheirOwnKeys() throws {
        let suite = "test.playbackPreferences.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = PlaybackPreferences(defaults: defaults)
        prefs.showScrubPreview = false
        prefs.preferServerTrickplay = true
        let reloaded = PlaybackPreferences(defaults: defaults)
        #expect(!reloaded.showScrubPreview)
        #expect(reloaded.preferServerTrickplay)
    }
}
