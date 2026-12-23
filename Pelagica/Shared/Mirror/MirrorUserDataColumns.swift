//
//  MirrorUserDataColumns.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorUserDataColumns: Equatable, Sendable {
    let played: Int
    let playbackPositionTicks: Int
    let playCount: Int
    let isFavorite: Int
    let unplayedItemCount: Int?
    let lastPlayedDate: Double?

    init(row: Row) {
        played = row["played"]
        playbackPositionTicks = row["playback_position_ticks"]
        playCount = row["play_count"]
        isFavorite = row["is_favorite"]
        unplayedItemCount = row["unplayed_item_count"]
        lastPlayedDate = row["last_played_date"]
    }

    init(dto item: BaseItemDto) {
        let userData = item.userData
        played = userData?.isPlayed == true ? 1 : 0
        playbackPositionTicks = userData?.playbackPositionTicks ?? 0
        playCount = userData?.playCount ?? 0
        isFavorite = userData?.isFavorite == true ? 1 : 0
        unplayedItemCount = userData?.unplayedItemCount
        lastPlayedDate = userData?.lastPlayedDate?.timeIntervalSince1970
    }
}
