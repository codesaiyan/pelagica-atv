import Foundation
import GRDB
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Mirror rows")
struct MirrorRowsTests {
    @Test func itemDecodesDTOAndOverridesUserDataColumns() throws {
        var decoded = BaseItemDto(id: "dto-id", name: "Movie", type: .movie)
        decoded.userData = UserItemDataDto(
            isFavorite: false,
            isLikes: true,
            isPlayed: false,
            itemID: "old-id",
            key: "old-key",
            playedPercentage: 12,
            rating: 7.5
        )
        let data = try MirrorJSON.encode(decoded)
        let row: Row = [
            "dto": data,
            "id": "row-id",
            "played": 1,
            "playback_position_ticks": 500,
            "play_count": 3,
            "is_favorite": 1,
            "unplayed_item_count": 2,
            "last_played_date": 1_700_000_000.0
        ]
        let item = try #require(MirrorRows.item(row))
        #expect(item.id == "dto-id")
        #expect(item.name == "Movie")
        #expect(item.userData?.itemID == "row-id")
        #expect(item.userData?.key == "old-key")
        #expect(item.userData?.isPlayed == true)
        #expect(item.userData?.isFavorite == true)
        #expect(item.userData?.playbackPositionTicks == 500)
        #expect(item.userData?.playCount == 3)
        #expect(item.userData?.unplayedItemCount == 2)
        #expect(item.userData?.lastPlayedDate == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(item.userData?.isLikes == true)
        #expect(item.userData?.rating == 7.5)
        #expect(item.userData?.playedPercentage == 12)
    }

    @Test func itemUsesDecodedIDWhenRowIDIsMissing() throws {
        let decoded = BaseItemDto(id: "dto-id", name: "Movie", type: .movie)
        let row: Row = [
            "dto": try MirrorJSON.encode(decoded),
            "played": 0,
            "playback_position_ticks": 0,
            "play_count": 0,
            "is_favorite": 0
        ]
        let item = try #require(MirrorRows.item(row))
        #expect(item.id == "dto-id")
        #expect(item.userData?.itemID == "dto-id")
        #expect(item.userData?.key == "dto-id")
        #expect(item.userData?.isPlayed == false)
        #expect(item.userData?.isFavorite == false)
        #expect(item.userData?.playbackPositionTicks == 0)
        #expect(item.userData?.lastPlayedDate == nil)
        #expect(item.userData?.unplayedItemCount == nil)
    }

    @Test func itemReturnsNilForInvalidJSON() {
        let row: Row = [
            "dto": Data("not-json".utf8),
            "id": "row-id",
            "played": 0,
            "playback_position_ticks": 0,
            "play_count": 0,
            "is_favorite": 0
        ]
        #expect(MirrorRows.item(row) == nil)
    }
}
