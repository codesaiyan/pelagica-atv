//
//  PlayerControlScrims.swift
//  Pelagica
//

import SwiftUI

/// Top and bottom gradients that carry the title and the transport over the picture.
struct PlayerControlScrims: View {
    let size: CGSize
    let visible: Bool

    var body: some View {
        VStack(spacing: LayoutSpacing.none) {
            LinearGradient(
                stops: PlayerControlsOverlay.titleScrimStops,
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: size.height * PlayerControlsOverlay.titleScrimHeightFraction)
            Spacer(minLength: 0)
            LinearGradient(
                stops: PlayerControlsOverlay.controlScrimStops,
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: size.height * PlayerControlsOverlay.controlScrimHeightFraction)
        }
        .ignoresSafeArea()
        .opacity(visible ? 1 : 0)
        .animation(visible ? .easeInOut(duration: 0.3) : .linear(duration: 0.5), value: visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
