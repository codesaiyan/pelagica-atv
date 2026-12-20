//
//  PlayerControlsHeaderView.swift
//  Pelagica
//

import SwiftUI

struct PlayerControlsHeaderView: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.close) {
            if let subtitle {
                Text(title)
                    .font(.bodyText)
                    .foregroundStyle(.white.opacity(0.85))
                Text(subtitle)
                    .font(.heroTitle)
            } else {
                Text(title)
                    .font(.heroTitle)
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }
}
