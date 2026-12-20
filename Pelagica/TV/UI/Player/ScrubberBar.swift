//
//  ScrubberBar.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Thin timeline in the tvOS system player style: the elapsed time follows the playhead, the remaining time sits on
/// the right, and a scrub shows a mark at the position it started from.
struct ScrubberBar: View {
    let clock: PlaybackClock
    let trickplay: TrickplayProvider?
    var isFocused = true
    var isPaused = false
    var holdDirection: MoveCommandDirection?
    var jumpDirection: MoveCommandDirection?

    @State private var previewWidth: CGFloat = 0
    @State private var trackWidth: CGFloat = 0
    @State private var elapsedContentWidth: CGFloat = 0
    @State private var remainingWidth: CGFloat = 0
    @State private var scrubOrigin: TimeInterval?

    private static let trackHeight: CGFloat = 12
    private static let headWidth: CGFloat = 4
    private static let headHeight: CGFloat = 26
    private static let originWidth: CGFloat = 3
    private static let originHeight: CGFloat = 22
    private static let barAreaHeight: CGFloat = 24
    private static let labelsHeight: CGFloat = 34
    private static let elapsedWidth: CGFloat = 150
    private static let elapsedWidthCompact: CGFloat = 110
    private static let previewGap: CGFloat = 28

    static func fraction(of seconds: TimeInterval, duration: TimeInterval) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(seconds / duration, 0), 1))
    }

    static func elapsedLabelWidth(isPaused: Bool, isScrubbing: Bool) -> CGFloat {
        isPaused || isScrubbing ? elapsedWidth : elapsedWidthCompact
    }

    static func elapsedLabelX(playheadX: CGFloat, elapsedWidth: CGFloat, trackWidth: CGFloat) -> CGFloat {
        min(max(0, playheadX - elapsedWidth / 2), max(0, trackWidth - elapsedWidth))
    }

    /// The remaining time steps aside when the elapsed time reaches it near the end, as in the system player.
    static func isRemainingLabelHidden(
        elapsedX: CGFloat,
        elapsedWidth: CGFloat,
        elapsedContentWidth: CGFloat,
        trackWidth: CGFloat,
        remainingWidth: CGFloat
    ) -> Bool {
        let elapsedReach = elapsedX + (elapsedWidth + elapsedContentWidth) / 2 + LayoutSpacing.section
        return elapsedReach > trackWidth - remainingWidth
    }

    /// The scrub target while scrubbing, otherwise the playback position
    private var displayedSeconds: TimeInterval { clock.scrubSeconds ?? clock.currentSeconds }
    private var durationSeconds: TimeInterval { clock.durationSeconds }
    private var isScrubbing: Bool { clock.scrubSeconds != nil }

    private var elapsedWidth: CGFloat {
        Self.elapsedLabelWidth(isPaused: isPaused, isScrubbing: isScrubbing)
    }

    var body: some View {
        VStack(spacing: LayoutSpacing.none) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.25))
                    .frame(height: Self.trackHeight)
                    .opacity(isFocused ? 1 : 0.55)
                Capsule()
                    .fill(.white)
                    .frame(width: trackWidth * fraction(of: displayedSeconds), height: Self.trackHeight)
                if let scrubOrigin, isScrubbing {
                    Capsule()
                        .fill(.white.opacity(0.65))
                        .frame(width: Self.originWidth, height: Self.originHeight)
                        .offset(x: trackWidth * fraction(of: scrubOrigin) - Self.originWidth / 2)
                }
                Capsule()
                    .fill(.white)
                    .frame(width: Self.headWidth, height: Self.headHeight)
                    .shadow(color: .black.opacity(DeviceCapabilities.usesSolidEffects ? 0 : 0.35), radius: 4)
                    .offset(x: trackWidth * fraction(of: displayedSeconds) - Self.headWidth / 2)
            }
            .frame(height: Self.barAreaHeight)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomLeading) {
                if let scrubSeconds = clock.scrubSeconds {
                    let center = trackWidth * fraction(of: scrubSeconds)
                    let leading = min(max(0, center - previewWidth / 2), max(0, trackWidth - previewWidth))
                    ScrubPreview(seconds: scrubSeconds, trickplay: trickplay)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { previewWidth = $0 }
                        .offset(x: leading, y: -(Self.barAreaHeight + Self.previewGap))
                }
            }

            timeLabels
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
        .onChange(of: clock.scrubSeconds) { old, new in
            if old == nil, new != nil {
                scrubOrigin = clock.currentSeconds
            } else if new == nil {
                scrubOrigin = nil
            }
        }
    }

    private var timeLabels: some View {
        let playheadX = trackWidth * fraction(of: displayedSeconds)
        let elapsedX = Self.elapsedLabelX(playheadX: playheadX, elapsedWidth: elapsedWidth, trackWidth: trackWidth)
        let isRemainingHidden = Self.isRemainingLabelHidden(
            elapsedX: elapsedX,
            elapsedWidth: elapsedWidth,
            elapsedContentWidth: elapsedContentWidth,
            trackWidth: trackWidth,
            remainingWidth: remainingWidth
        )
        return ZStack(alignment: .topLeading) {
            HStack(spacing: LayoutSpacing.snug) {
                if holdDirection == .left {
                    holdIndicator(.left)
                } else if jumpDirection == .left {
                    jumpIndicator(.left)
                }
                Text(Self.format(displayedSeconds))
                if holdDirection == .right {
                    holdIndicator(.right)
                } else if isPaused {
                    Image(systemName: "pause.circle")
                        .accessibilityHidden(true)
                } else if jumpDirection == .right {
                    jumpIndicator(.right)
                }
            }
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { elapsedContentWidth = $0 }
            .frame(width: elapsedWidth)
            .offset(x: elapsedX)

            HStack(spacing: LayoutSpacing.none) {
                Spacer(minLength: 0)
                Text("-" + Self.format(max(0, durationSeconds - displayedSeconds)))
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { remainingWidth = $0 }
                    .opacity(isRemainingHidden ? 0 : 1)
            }
        }
        .font(.playerTimecode)
        .foregroundStyle(.white.opacity(isFocused ? 1 : 0.65))
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
        .frame(height: Self.labelsHeight)
        .padding(.top, LayoutSpacing.compact)
    }

    private func fraction(of seconds: TimeInterval) -> CGFloat {
        Self.fraction(of: seconds, duration: durationSeconds)
    }

    /// Seconds skipped by a left or right press while playing, shown beside the elapsed time as in the system player.
    private func jumpIndicator(_ direction: MoveCommandDirection) -> some View {
        Image(systemName: direction == .left ? "gobackward.10" : "goforward.10")
            .accessibilityHidden(true)
    }

    /// Fast rewind or fast forward while an arrow is held from the remote.
    private func holdIndicator(_ direction: MoveCommandDirection) -> some View {
        Image(systemName: direction == .left ? "backward.circle" : "forward.circle")
            .accessibilityHidden(true)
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
