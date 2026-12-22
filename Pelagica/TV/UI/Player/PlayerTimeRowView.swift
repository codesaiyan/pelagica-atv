//
//  PlayerTimeRowView.swift
//  Pelagica
//

import SwiftUI

/// Elapsed time on the left and time remaining on the right.
/// An end-time estimate sits beside the remaining time. A seek readout follows the knob and steps
/// aside from the clocks at the ends of the track.
struct PlayerTimeRowView: View {
    let clock: PlaybackClock
    let displayedSeconds: TimeInterval
    let durationSeconds: TimeInterval
    let progress: CGFloat
    let isPaused: Bool
    let readout: SeekReadout?

    @State private var readoutWidth: CGFloat = 0
    @State private var remainingWidth: CGFloat = 0
    @State private var endWidth: CGFloat = 0

    var body: some View {
        let remaining = max(0, durationSeconds - displayedSeconds)
        GeometryReader { proxy in
            let width = proxy.size.width
            let half = readoutWidth / 2
            let readoutCenter = max(half, min(max(half, width - half), width * progress))
            let endStart = width - remainingWidth - LayoutSpacing.snug - endWidth
            let readoutCoversEnd = readout != nil && endWidth > 0 && readoutCenter + half > endStart
            ZStack(alignment: .leading) {
                HStack(spacing: LayoutSpacing.snug) {
                    if isPaused {
                        Image(systemName: "pause.fill")
                            .font(.playerReadout)
                            .transition(.opacity.combined(with: .scale(scale: 0.6)))
                    }
                    Text(ScrubberBar.format(displayedSeconds))
                    Spacer(minLength: 0)
                    PlayerEndTimeText(clock: clock, isPaused: isPaused)
                        .opacity(readoutCoversEnd ? 0 : 1)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { newWidth in
                            if endWidth != newWidth { endWidth = newWidth }
                        }
                    Text("-" + ScrubberBar.format(remaining))
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { newWidth in
                            if remainingWidth != newWidth { remainingWidth = newWidth }
                        }
                }
                .font(.playerTimeRow)
                .foregroundStyle(.white.opacity(0.7))
                .transaction { transaction in
                    transaction.animation = .smooth(duration: 0.25)
                }

                if let readout {
                    SeekReadoutView(readout: readout)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { newWidth in
                            if readoutWidth != newWidth { readoutWidth = newWidth }
                        }
                        .offset(x: readoutCenter - half)
                }
            }
            .frame(width: width, height: LayoutSpacing.xLarge, alignment: .leading)
        }
        .frame(height: LayoutSpacing.xLarge)
        .animation(.easeInOut(duration: 0.2), value: isPaused)
        .animation(.easeInOut(duration: 0.2), value: readout)
    }
}
