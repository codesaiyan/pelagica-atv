//
//  PlaybackEndEstimate.swift
//  Pelagica
//

import Foundation

/// Pure estimate of when the current title ends.
nonisolated enum PlaybackEndEstimate {
    struct Input {
        let duration: TimeInterval
        let remainingSeconds: TimeInterval
        let scrubSeconds: TimeInterval?
        let isPaused: Bool
        /// Pelagica plays at 1x today, so the rate stays a parameter for a later speed control.
        let rate: Double
        let sampledAt: Date
        let now: Date
    }

    static func endDate(_ input: Input) -> Date? {
        guard input.duration > 0, input.duration.isFinite,
              input.rate > 0, input.rate.isFinite else { return nil }
        let remaining: TimeInterval
        if let scrubSeconds = input.scrubSeconds {
            remaining = max(0, input.duration - scrubSeconds)
        } else {
            remaining = max(0, input.remainingSeconds)
        }
        guard remaining.isFinite, remaining > 0 else { return nil }
        let anchor = input.scrubSeconds != nil || input.isPaused ? input.now : input.sampledAt
        return anchor.addingTimeInterval(remaining / input.rate)
    }
}
