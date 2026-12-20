//
//  PlayerControlsHeaderView.swift
//  Pelagica
//

import SwiftUI

struct PlayerControlsHeaderView: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let subtitle {
                Text(title)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(subtitle)
                    .font(.system(size: 40, weight: .bold))
            } else {
                Text(title)
                    .font(.system(size: 40, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
    }
}
