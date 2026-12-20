//
//  PlaybackClock.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import JellyfinAPI
import Observation

@Observable
final class PlaybackClock {
    var currentSeconds: TimeInterval = 0
    var durationSeconds: TimeInterval = 0
    /// Where the user is scrubbing to, before the seek is committed. `nil` when not scrubbing.
    var scrubSeconds: TimeInterval?
}
