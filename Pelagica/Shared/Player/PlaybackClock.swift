//
//  PlaybackClock.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import Foundation
import JellyfinAPI
import Observation

@Observable
final class PlaybackClock {
    var currentSeconds: TimeInterval = 0
    var durationSeconds: TimeInterval = 0
    /// Seconds left at `remainingSampledAt`, used for the end-time estimate.
    var remainingSeconds: TimeInterval = 0
    var remainingSampledAt = Date()
    /// End of the buffered range ahead of the playhead.
    var bufferedSeconds: TimeInterval = 0
    /// Where the user is scrubbing to, before the seek is committed. `nil` when not scrubbing.
    var scrubSeconds: TimeInterval?
}
