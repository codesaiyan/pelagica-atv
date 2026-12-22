//
//  PlayerControlScrims.swift
//  Pelagica
//

import SwiftUI

/// Top and bottom gradients that carry the title and the transport over the picture.
struct PlayerControlScrims: View {
    let visible: Bool

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: LayoutSpacing.none) {
                LinearGradient(
                    stops: PlayerControlsOverlay.titleScrimStops,
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: proxy.size.height * PlayerControlsOverlay.titleScrimHeightFraction)
                Spacer(minLength: 0)
                LinearGradient(
                    stops: PlayerControlsOverlay.controlScrimStops,
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: proxy.size.height * PlayerControlsOverlay.controlScrimHeightFraction)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .opacity(visible ? 1 : 0)
        .animation(visible ? .easeInOut(duration: 0.3) : .linear(duration: 0.5), value: visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
