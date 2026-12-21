//
//  PlayerGlassPill.swift
//  Pelagica
//

import SwiftUI

/// Chrome of a floating player pill over moving video.
struct PlayerGlassPill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, LayoutSpacing.section)
            .padding(.vertical, LayoutSpacing.medium)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
            )
            .overlay(
                Capsule()
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }
}

extension View {
    func playerGlassPill() -> some View {
        modifier(PlayerGlassPill())
    }
}
