//
//  PlaybackScrubPolicy.swift
//  Pelagica
//

import Foundation

/// Pure seek and scrub bounds for the player.
nonisolated enum PlaybackScrubPolicy {
    static func seekTarget(seconds: TimeInterval, duration: TimeInterval) -> TimeInterval {
        let upperBound = duration > 0 ? duration - 1 : .greatestFiniteMagnitude
        return min(max(0, seconds), upperBound)
    }

    static func shouldReport(seconds: TimeInterval, lastReported: TimeInterval) -> Bool {
        abs(seconds - lastReported) >= 1
    }
}
