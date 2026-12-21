//
//  PlayerTrackLabels.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure display names for player audio and subtitle streams.
enum PlayerTrackLabels {
    static func audioTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.audio) \(stream.index ?? 0)"
    }

    static func subtitleTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.subtitle) \(stream.index ?? 0)"
    }
}
