//
//  MirrorRows.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorRows {
    static func item(_ row: Row) -> BaseItemDto? {
        let data: Data = row["dto"]
        guard var item = try? MirrorJSON.decode(data) else { return nil }
        let rowID: String? = row["id"]
        let id = rowID ?? item.id ?? ""
        var userData = item.userData ?? UserItemDataDto(key: id)
        let played: Int = row["played"]
        let playbackPositionTicks: Int = row["playback_position_ticks"]
        let playCount: Int = row["play_count"]
        let isFavorite: Int = row["is_favorite"]
        let unplayedItemCount: Int? = row["unplayed_item_count"]
        let lastPlayedDate: Double? = row["last_played_date"]
        userData.itemID = id
        userData.isPlayed = played != 0
        userData.playbackPositionTicks = playbackPositionTicks
        userData.playCount = playCount
        userData.isFavorite = isFavorite != 0
        userData.unplayedItemCount = unplayedItemCount
        userData.lastPlayedDate = lastPlayedDate.map(Date.init(timeIntervalSince1970:))
        item.userData = userData
        return item
    }
}
