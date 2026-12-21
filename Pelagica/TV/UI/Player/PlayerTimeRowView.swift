//
//  PlayerTimeRowView.swift
//  Pelagica
//

import SwiftUI

/// Elapsed time on the left and time remaining on the right.
/// A seek readout follows the knob and steps aside from the clocks at the ends of the track.
struct PlayerTimeRowView: View {
    let displayedSeconds: TimeInterval
    let durationSeconds: TimeInterval
    let progress: CGFloat
    let isPaused: Bool
    let readout: SeekReadout?

    @State private var width: CGFloat = 0
    @State private var readoutWidth: CGFloat = 0

    var body: some View {
        let remaining = max(0, durationSeconds - displayedSeconds)
        ZStack(alignment: .leading) {
            HStack(spacing: LayoutSpacing.snug) {
                if isPaused {
                    Image(systemName: "pause.fill")
                        .font(.playerReadout)
                        .transition(.opacity.combined(with: .scale(scale: 0.6)))
                }
                Text(ScrubberBar.format(displayedSeconds))
                Spacer(minLength: 0)
                Text("-" + ScrubberBar.format(remaining))
            }
            .font(.playerTimeRow)
            .foregroundStyle(.white.opacity(0.7))
            .transaction { transaction in
                transaction.animation = .smooth(duration: 0.25)
            }

            if let readout {
                let half = readoutWidth / 2
                let center = max(half, min(max(half, width - half), width * progress))
                SeekReadoutView(readout: readout)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { newWidth in
                        readoutWidth = newWidth
                    }
                    .offset(x: center - half)
            }
        }
        .frame(height: LayoutSpacing.xLarge)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            width = newWidth
        }
        .animation(.easeInOut(duration: 0.2), value: isPaused)
    }
}
