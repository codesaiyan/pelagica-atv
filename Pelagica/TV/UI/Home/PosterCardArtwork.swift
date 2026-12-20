//
//  PosterCardArtwork.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

struct PosterCardArtwork: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let isFocused: Bool

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        ZStack {
            if let url = imageURL, let request = ArtworkImage.request(for: url) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
            } else {
                Color.white.opacity(0.06)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                .strokeBorder(homeCardFocusRing, lineWidth: 5)
                .opacity(isFocused ? 1 : 0)
        }
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private var imageURL: URL? {
        guard let client else { return nil }
        return ArtworkURL.card(
            for: item,
            client: client,
            pixelWidth: Int((width * displayScale).rounded()),
            pixelHeight: Int((height * displayScale).rounded())
        )
    }
}
