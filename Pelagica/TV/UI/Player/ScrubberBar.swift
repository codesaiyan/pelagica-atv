//
//  ScrubberBar.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Sodalite-style timeline: scrub preview card or clock, progress bar with seek trail, and the time row.
struct ScrubberBar: View {
    let clock: PlaybackClock
    let trickplay: TrickplayProvider?
    var isFocused = true
    var isPaused = false
    var readout: SeekReadout?

    @State private var scrubOriginSeconds: TimeInterval?

    private var displayedSeconds: TimeInterval { clock.scrubSeconds ?? clock.currentSeconds }
    private var durationSeconds: TimeInterval { clock.durationSeconds }
    private var isScrubbing: Bool { clock.scrubSeconds != nil }
    private var progress: CGFloat { Self.fraction(of: displayedSeconds, duration: durationSeconds) }
    private var scrubStartProgress: CGFloat {
        Self.fraction(of: scrubOriginSeconds ?? clock.currentSeconds, duration: durationSeconds)
    }

    var body: some View {
        VStack(spacing: LayoutSpacing.close) {
            if let scrubSeconds = clock.scrubSeconds {
                PlayerScrubPreviewArea(seconds: scrubSeconds, trickplay: trickplay)
            }
            PlayerProgressBarView(
                progress: progress,
                bufferedProgress: CGFloat(PlaybackBufferPolicy.fraction(
                    buffered: clock.bufferedSeconds,
                    duration: durationSeconds
                )),
                isActive: isFocused || isScrubbing,
                readout: readout,
                scrubStartProgress: scrubStartProgress
            )
            PlayerTimeRowView(
                clock: clock,
                displayedSeconds: displayedSeconds,
                durationSeconds: durationSeconds,
                progress: progress,
                isPaused: isPaused,
                readout: readout
            )
        }
        .onChange(of: clock.scrubSeconds) { old, new in
            if old == nil, new != nil {
                scrubOriginSeconds = clock.currentSeconds
            } else if new == nil {
                scrubOriginSeconds = nil
            }
        }
    }

    static func fraction(of seconds: TimeInterval, duration: TimeInterval) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(seconds / duration, 0), 1))
    }

    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let duration = Duration.seconds(total)
        if total >= 3600 {
            return duration.formatted(.time(pattern: .hourMinuteSecond))
        }
        return duration.formatted(.time(pattern: .minuteSecond))
    }
}
