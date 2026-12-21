//
//  NextEpisodePolicy.swift
//  Pelagica
//

import Foundation

/// Pure rules for the next-episode prompt, countdown and automatic advance.
nonisolated enum NextEpisodePolicy {
    static let countdownSeconds: TimeInterval = 10
    static let promptWindowSeconds: TimeInterval = 30
    /// An outro marker further than this from the end is not a credits marker.
    static let creditsTailSeconds: TimeInterval = 120

    static func isValidOutroMarker(
        _ range: ClosedRange<TimeInterval>,
        runtime: TimeInterval?
    ) -> Bool {
        guard let runtime, runtime > 0, range.lowerBound >= 0 else { return false }
        return range.upperBound >= runtime - creditsTailSeconds
    }

    /// Seconds remaining when the prompt opens.
    static func promptThreshold(
        runtime: TimeInterval?,
        outroRange: ClosedRange<TimeInterval>?
    ) -> TimeInterval {
        guard let runtime, let outroRange, isValidOutroMarker(outroRange, runtime: runtime) else {
            return promptWindowSeconds
        }
        return max(0, runtime - outroRange.lowerBound)
    }

    static func showsPrompt(
        remaining: TimeInterval,
        runtime: TimeInterval?,
        outroRange: ClosedRange<TimeInterval>?
    ) -> Bool {
        remaining <= promptThreshold(runtime: runtime, outroRange: outroRange)
    }

    /// Countdown to display, or `nil` when the prompt is open but no ring is shown yet.
    static func countdown(
        remaining: TimeInterval,
        runtime: TimeInterval?,
        outroRange: ClosedRange<TimeInterval>?
    ) -> NextEpisodeCountdown? {
        guard showsPrompt(remaining: remaining, runtime: runtime, outroRange: outroRange) else {
            return nil
        }
        if let runtime, let outroRange, isValidOutroMarker(outroRange, runtime: runtime) {
            let anchor = max(0, runtime - outroRange.lowerBound)
            let total = min(countdownSeconds, anchor)
            let startRemaining = anchor - total
            return NextEpisodeCountdown(
                remaining: min(total, max(0, remaining - startRemaining)),
                total: total
            )
        }
        guard remaining <= countdownSeconds else { return nil }
        return NextEpisodeCountdown(remaining: max(0, remaining), total: countdownSeconds)
    }

    static func shouldAutoAdvance(
        remaining: TimeInterval,
        runtime: TimeInterval?,
        outroRange: ClosedRange<TimeInterval>?
    ) -> Bool {
        if let runtime, let outroRange, isValidOutroMarker(outroRange, runtime: runtime) {
            let anchor = max(0, runtime - outroRange.lowerBound)
            let total = min(countdownSeconds, anchor)
            return remaining <= anchor - total
        }
        return remaining <= 0
    }
}

/// Remaining and total seconds of the next-episode countdown.
nonisolated struct NextEpisodeCountdown: Equatable, Sendable {
    let remaining: TimeInterval
    let total: TimeInterval

    /// Depleting arc fraction around the play glyph, in 0...1.
    static func ringTarget(remaining: TimeInterval, total: TimeInterval) -> Double {
        guard total > 0 else { return 0 }
        return min(max(remaining / total, 0), 1)
    }

    var ringTarget: Double {
        Self.ringTarget(remaining: remaining, total: total)
    }
}
