//
//  NextEpisodePolicy.swift
//  Pelagica
//

import Foundation

/// Pure rules for the next-episode prompt, countdown and successor warm timing.
nonisolated enum NextEpisodePolicy {
    /// Default countdown length while Pelagica has no playback settings screen.
    static let countdownSeconds: TimeInterval = 10
    /// How far from the end the prompt opens when the server has no outro marker.
    static let fallbackWindowSeconds: TimeInterval = 30
    /// How far ahead of the switch the successor is warmed.
    static let successorWarmLeadSeconds: TimeInterval = 120
    /// Minimum tail that still counts as credits when the outro marker ends.
    static let creditsTailAllowanceFloor: TimeInterval = 300

    /// Where the countdown sits: over the credits marker, or at the end of the source.
    enum CountdownAnchor: String, CaseIterable, Sendable, Identifiable {
        case outro
        case end

        var id: String { rawValue }
    }

    /// Without an outro marker there is no credits anchor, so the countdown sits at the end.
    static func effectiveAnchor(preferred: CountdownAnchor, hasOutroMarker: Bool) -> CountdownAnchor {
        hasOutroMarker ? preferred : .end
    }

    /// Seconds the countdown starts from, or `nil` while it stays unarmed and ringless.
    /// Neither anchor lets the countdown outlive the source.
    static func countdownStart(
        anchor: CountdownAnchor,
        lengthSeconds: TimeInterval,
        remainingSeconds: TimeInterval
    ) -> Int? {
        guard lengthSeconds > 0, remainingSeconds.isFinite, remainingSeconds > 0 else { return nil }
        let left = max(1, Int(ceil(remainingSeconds)))
        switch anchor {
        case .outro: return min(Int(lengthSeconds), left)
        case .end: return remainingSeconds <= lengthSeconds ? left : nil
        }
    }

    /// Five minutes, or a tenth of the runtime on anything longer than 50 minutes.
    static func creditsTailAllowance(runtime: TimeInterval) -> TimeInterval {
        max(creditsTailAllowanceFloor, runtime / 10)
    }

    /// The credits marker the end flow may use, or `nil` when it sits too far from the end.
    /// Without a runtime there is nothing to measure against, so the marker stands.
    static func endCredits(
        _ marker: ClosedRange<TimeInterval>?,
        runtime: TimeInterval?
    ) -> ClosedRange<TimeInterval>? {
        guard let marker else { return nil }
        guard let runtime, runtime > 0 else { return marker }
        let tail = runtime - marker.upperBound
        return tail <= creditsTailAllowance(runtime: runtime) ? marker : nil
    }

    /// True while the playhead sits in the window that shows the prompt.
    /// With a marker the credits define the window. Without one it is under 30 seconds left.
    static func isInsideTriggerWindow(
        outroStartSeconds: TimeInterval?,
        sourceTime: TimeInterval,
        remainingSeconds: TimeInterval
    ) -> Bool {
        if let outroStartSeconds { return sourceTime >= outroStartSeconds }
        return remainingSeconds < fallbackWindowSeconds
    }

    /// True once the successor is close enough to warm. Two minutes instead of the trigger window,
    /// so the request finishes before the switch.
    static func shouldWarmSuccessor(
        outroStartSeconds: TimeInterval?,
        sourceTime: TimeInterval,
        remainingSeconds: TimeInterval
    ) -> Bool {
        if let outroStartSeconds {
            return sourceTime >= outroStartSeconds - successorWarmLeadSeconds
        }
        return remainingSeconds < successorWarmLeadSeconds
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
