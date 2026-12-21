//
//  PlayerProgressBarView.swift
//  Pelagica
//

import SwiftUI

/// Sodalite-style timeline: a thin track that thickens when active, a played tint, the seek trail and a knob.
struct PlayerProgressBarView: View {
    let progress: CGFloat
    let bufferedProgress: CGFloat
    let isActive: Bool
    let readout: SeekReadout?
    let scrubStartProgress: CGFloat

    @State private var width: CGFloat = 0

    private static let trackHeight: CGFloat = 6
    private static let activeTrackHeight: CGFloat = 10
    private static let knobSize: CGFloat = 14
    private static let activeKnobSize: CGFloat = 22
    private static let barHeight: CGFloat = 24

    var body: some View {
        let trackHeight = isActive ? Self.activeTrackHeight : Self.trackHeight
        let knobSize = isActive ? Self.activeKnobSize : Self.knobSize
        let knobX = max(0, min(width, width * progress))
        let bufferedX = max(0, min(width, width * bufferedProgress))
        ZStack(alignment: .leading) {
            Capsule()
                .fill(.white.opacity(0.3))
                .frame(height: trackHeight)
            if bufferedX > knobX {
                Capsule()
                    .fill(.white.opacity(0.4))
                    .frame(width: bufferedX, height: trackHeight)
            }
            Capsule()
                .fill(.white)
                .frame(width: knobX, height: trackHeight)
            SeekTrail(
                readout: readout,
                originX: max(0, min(width, width * scrubStartProgress)),
                knobX: knobX,
                trackHeight: trackHeight
            )
            Circle()
                .fill(.white)
                .frame(width: knobSize, height: knobSize)
                .shadow(color: .black.opacity(DeviceCapabilities.usesSolidEffects ? 0 : 0.4), radius: 3, y: 1)
                .offset(x: knobX - knobSize / 2)
        }
        .frame(height: Self.barHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            width = newWidth
        }
        .animation(.easeInOut(duration: 0.2), value: isActive)
    }
}
