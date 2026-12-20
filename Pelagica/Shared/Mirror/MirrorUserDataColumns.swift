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
}
