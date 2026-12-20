//
//  PlaybackSubtitleOverride.swift
//  Pelagica
//

import JellyfinAPI
import Foundation

enum PlaybackSubtitleOverride: Hashable, Sendable {
    case off
    case stream(Int)
}
