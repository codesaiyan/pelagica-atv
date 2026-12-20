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
                    .font(.subheading)
                    .foregroundStyle(.white.opacity(0.7))
                Text(subtitle)
                    .font(.screenTitle)
            } else {
                Text(title)
                    .font(.screenTitle)
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
    }
}
