//
//  PlaybackTarget.swift
//  Pelagica
//

import JellyfinAPI
import Foundation

enum PlaybackSubtitleOverride: Hashable, Sendable {
    case off
    case stream(Int)
}

struct PlaybackTarget: Identifiable {
    let id = UUID()
    let item: BaseItemDto
    let startTicks: Int
    /// The version chosen on the detail page, so the player starts that file.
    var mediaSourceID: String?
    /// The audio and subtitle chosen on the detail page.
    var audioStreamIndex: Int?
    var subtitleOverride: PlaybackSubtitleOverride?
    var queue: [BaseItemDto] = []
    var queueIndex = 0
}
