//
//  PlaybackEndEstimate.swift
//  Pelagica
//

import Foundation

/// Pure estimate of when the current title ends.
nonisolated enum PlaybackEndEstimate {
    struct Input {
        let duration: TimeInterval
        let position: TimeInterval
        let scrubSeconds: TimeInterval?
        let isPaused: Bool
        /// Pelagica plays at 1x today, so the rate stays a parameter for a later speed control.
        let rate: Double
        let sampledAt: Date
        let now: Date
    }

    static func endDate(_ input: Input) -> Date? {
        guard input.duration > 0, input.rate > 0 else { return nil }
        let displayed = input.scrubSeconds ?? input.position
        let remaining = max(0, input.duration - displayed)
        let anchor = input.scrubSeconds != nil || input.isPaused ? input.now : input.sampledAt
        return anchor.addingTimeInterval(remaining / input.rate)
    }
}
