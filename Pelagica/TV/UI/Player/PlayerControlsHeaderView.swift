//
//  PlayerControlsHeaderView.swift
//  Pelagica
//

import SwiftUI

/// Two-line player title: the series or item name, then the episode or year line.
struct PlayerControlsHeaderView: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
            Text(title)
                .font(.playerTitleHeader)
                .foregroundStyle(.white)
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(.playerTitleSubtitle)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
        }
    }
}
