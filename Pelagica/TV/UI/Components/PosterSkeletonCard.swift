//
//  PosterSkeletonCard.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct PosterSkeletonCard: View {
    var body: some View {
        SkeletonView()
            .frame(
                width: PelagicaTheme.posterWidth,
                height: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
            )
            .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous))
    }
}
