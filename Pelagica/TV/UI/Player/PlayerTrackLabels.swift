//
//  PlayerTrackLabels.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure display names for player audio and subtitle streams.
nonisolated enum PlayerTrackLabels {
    static func audioTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.audio) \(stream.index ?? 0)"
    }

    static func subtitleTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.subtitle) \(stream.index ?? 0)"
    }

    /// Short track name for a focused transport chip.
    static func shortTitle(for stream: MediaStream) -> String? {
        stream.displayTitle ?? stream.language
    }
}
