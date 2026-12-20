//
//  WatchedBadge.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// The green check on a watched title.
struct WatchedBadge: View {
    var size: CGFloat = PelagicaTheme.watchedBadgeSize

    var body: some View {
        Image(systemName: "checkmark")
            .font(.icon(size: size * 0.53, weight: .bold))
            .foregroundStyle(Color(white: 0.13))
            .frame(width: size, height: size)
            .background(PelagicaTheme.watchedGreen, in: .circle)
            .overlay {
                AnyShape(.circle).stroke(Color.white.opacity(0.32), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            .accessibilityLabel(Text("Watched"))
    }
}
