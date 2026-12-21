//
//  PlayerBufferingIndicator.swift
//  Pelagica
//

import SwiftUI

/// Spinner shown while the engine buffers.
struct PlayerBufferingIndicator: View {
    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            ProgressView()
                .tint(.white)
            Text(Strings.Player.buffering)
                .font(.sectionLabel)
                .foregroundStyle(.white)
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }
}
