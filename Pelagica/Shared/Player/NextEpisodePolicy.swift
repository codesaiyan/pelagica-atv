//
//  NextEpisodePolicy.swift
//  Pelagica
//

import Foundation

/// Pure rules for the next-episode prompt, countdown and successor warm timing.
nonisolated enum NextEpisodePolicy {
    /// Default countdown length while Pelagica has no playback settings screen.
    static let countdownSeconds: Int = 10
    /// Default countdown anchor: the credits marker, or the end without one.
    static let defaultCountdownAnchor: CountdownAnchor = .outro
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
        lengthSeconds: Int,
        remainingSeconds: TimeInterval
    ) -> Int? {
        guard lengthSeconds > 0, remainingSeconds.isFinite, remainingSeconds > 0 else { return nil }
        let left = max(1, Int(ceil(remainingSeconds)))
        switch anchor {
        case .outro: return min(lengthSeconds, left)
        case .end: return remainingSeconds <= Double(lengthSeconds) ? left : nil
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

    /// What the session does when the engine reports end-of-media.
    enum EndOfPlaybackOutcome: Equatable {
        /// Playback never produced a frame, or the countdown already owns the switch.
        case ignore
        /// Show the prompt and start the countdown.
        case showOverlayAndAdvance
        /// Switch now without showing the prompt again: it was dismissed earlier, or its
        /// countdown was cancelled after the episode was allowed to play out.
        case advanceWithoutOverlay
        /// Nothing follows, or the viewer rejected the successor. Close the player.
        case dismissPlayer
    }

    /// State the session contributes when the engine reports end-of-media.
    struct EndOfPlaybackState: Equatable, Sendable {
        let hasStartedPlaying: Bool
        let hasNextEpisode: Bool
        let advanceCancelled: Bool
        let overlayDismissed: Bool
        let countdownRunning: Bool
        let overlayVisible: Bool
    }

    /// Routes end-of-media. A prompt dismissed while the source still runs keeps the advance:
    /// it clears the card off the credits, then the successor follows at the real end.
    static func endOfPlaybackOutcome(_ state: EndOfPlaybackState) -> EndOfPlaybackOutcome {
        guard state.hasStartedPlaying else { return .ignore }
        let willAdvance = state.hasNextEpisode && !state.advanceCancelled
        if willAdvance {
            if state.countdownRunning { return .ignore }
            if state.overlayDismissed { return .advanceWithoutOverlay }
            return .showOverlayAndAdvance
        }
        return state.overlayVisible ? .ignore : .dismissPlayer
    }
}

/// The depleting arc fraction around the next-episode play glyph.
nonisolated enum NextEpisodeCountdown {
    /// The fraction the ring must arrive at during this tick, or nil when no countdown is
    /// running. `total` is what the countdown started from, not a fixed default. Returning the
    /// tick's own fraction would draw the ring a second behind, so the target is the next
    /// second's value and the arc lands on zero exactly when the next episode starts.
    static func ringTarget(remaining: Int, total: Int) -> Double? {
        guard total > 0, remaining > 0 else { return nil }
        return min(1, Double(remaining - 1) / Double(total))
    }
}
