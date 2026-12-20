//
//  ScrubberBar.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ScrubberBar: View {
    let clock: PlaybackClock
    let trickplay: TrickplayProvider?

    @State private var previewWidth: CGFloat = 0
    @State private var trackWidth: CGFloat = 0

    private static let trackHeight: CGFloat = 10
    private static let headWidth: CGFloat = 6
    private static let headHeight: CGFloat = 30
    private static let previewGap: CGFloat = 28

    /// The scrub target while scrubbing, otherwise the playback position
    private var displayedSeconds: TimeInterval { clock.scrubSeconds ?? clock.currentSeconds }
    private var durationSeconds: TimeInterval { clock.durationSeconds }

    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white.opacity(clock.scrubSeconds == nil ? 1 : 0.5))
                    .frame(width: trackWidth * fraction(of: clock.currentSeconds))
            }
            .frame(height: Self.trackHeight)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
            .overlay(alignment: .leading) {
                if let scrubSeconds = clock.scrubSeconds {
                    Capsule().fill(.white)
                        .frame(width: Self.headWidth, height: Self.headHeight)
                        .offset(x: trackWidth * fraction(of: scrubSeconds) - Self.headWidth / 2)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if let scrubSeconds = clock.scrubSeconds {
                    let center = trackWidth * fraction(of: scrubSeconds)
                    let leading = min(max(0, center - previewWidth / 2), max(0, trackWidth - previewWidth))
                    ScrubPreview(seconds: scrubSeconds, trickplay: trickplay)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { previewWidth = $0 }
                        .offset(x: leading, y: -(Self.trackHeight + Self.previewGap))
                }
            }

            HStack {
                Text(Self.format(displayedSeconds))
                Spacer()
                Text("-" + Self.format(max(0, durationSeconds - displayedSeconds)))
            }
            .font(.timecode)
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    private func fraction(of seconds: TimeInterval) -> CGFloat {
        guard durationSeconds > 0 else { return 0 }
        return CGFloat(min(max(seconds / durationSeconds, 0), 1))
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
