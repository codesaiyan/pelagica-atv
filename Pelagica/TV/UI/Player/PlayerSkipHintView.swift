//
//  PlayerSkipHintView.swift
//  Pelagica
//

import SwiftUI

/// Floating skip hint shown in the bottom-right corner while the transport is hidden.
struct PlayerSkipHintView: View {
    let title: String

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(spacing: PlayerPillLayout.iconSpacing) {
            Image(systemName: PlayerChipFace.skipSegmentIcon)
                .font(.playerPillLabel)
            Text(title)
                .font(.playerPillLabel)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .playerGlassPill()
        .overlay(
            Capsule()
                .strokeBorder(.white, lineWidth: PlayerPillLayout.focusStrokeWidth)
                .opacity(isFocused ? 1 : 0)
        )
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}
