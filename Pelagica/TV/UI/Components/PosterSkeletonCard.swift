//
//  PosterSkeletonCard.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct PosterSkeletonCard: View {
    var body: some View {
        RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .frame(
                width: PelagicaTheme.posterWidth,
                height: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
            )
    }
}
