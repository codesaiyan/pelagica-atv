//
//  PlaybackTarget.swift
//  Pelagica
//

import JellyfinAPI
import Foundation

struct PlaybackTarget: Identifiable {
    let id = UUID()
    let item: BaseItemDto
    let startTicks: Int
    /// The version chosen on the detail page, so the player starts that file.
    var mediaSourceID: String?
    var queue: [BaseItemDto] = []
    var queueIndex = 0
}
