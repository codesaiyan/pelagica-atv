//
//  PlayerGlassPill.swift
//  Pelagica
//

import SwiftUI

/// Geometry shared by the floating skip hint and next-episode prompt, so both read as one row.
enum PlayerPillLayout {
    static let iconSpacing = LayoutSpacing.close
    static let stackSpacing = LayoutSpacing.close
    static let stackWidth: CGFloat = 420
    static let labelLineHeight: CGFloat = 34
    static let metadataLineHeight: CGFloat = 30
    static let verticalPadding = LayoutSpacing.pillVertical
    static let pillHeight = labelLineHeight + verticalPadding * 2
    static let stackHeight = metadataLineHeight + stackSpacing + pillHeight
    static let metadataOverhang = LayoutSpacing.screenEdge / 2
    static let ringDiameter = labelLineHeight
    static let focusStrokeWidth: CGFloat = 4
    static let metadataShadowRadius: CGFloat = 6
    static let metadataShadowY: CGFloat = 2
}

/// Chrome of a floating player pill over moving video.
struct PlayerGlassPill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, LayoutSpacing.section)
            .padding(.vertical, PlayerPillLayout.verticalPadding)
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
