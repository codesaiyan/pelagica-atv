//
//  MirrorRows.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorRows {
    static func item(_ row: Row, decoder: JSONDecoder? = nil) -> BaseItemDto? {
        let data: Data = row["dto"]
        guard let decoded = try? MirrorJSON.decode(data, using: decoder) else { return nil }
        let rowID: String? = row["id"]
        let id = rowID ?? decoded.id ?? ""
        let existingUserData = decoded.userData
        let played: Int = row["played"]
        let playbackPositionTicks: Int = row["playback_position_ticks"]
        let playCount: Int = row["play_count"]
        let isFavorite: Int = row["is_favorite"]
        let unplayedItemCount: Int? = row["unplayed_item_count"]
        let lastPlayedDate: Double? = row["last_played_date"]
        let userData = UserItemDataDto(
            isFavorite: isFavorite != 0,
            isLikes: existingUserData?.isLikes,
            isPlayed: played != 0,
            itemID: id,
            key: existingUserData?.key ?? id,
            lastPlayedDate: lastPlayedDate.map(Date.init(timeIntervalSince1970:)),
            playCount: playCount,
            playbackPositionTicks: playbackPositionTicks,
            playedPercentage: existingUserData?.playedPercentage,
            rating: existingUserData?.rating,
            unplayedItemCount: unplayedItemCount
        )
        var item = decoded
        item.userData = userData
        return item
    }
}
