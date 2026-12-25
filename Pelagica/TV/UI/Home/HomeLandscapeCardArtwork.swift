//
//  HomeLandscapeCardArtwork.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

struct HomeLandscapeCardArtwork: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let isFocused: Bool

    private var width: CGFloat { PelagicaTheme.continueWatchingWidth }
    private var height: CGFloat { width / PelagicaTheme.landscapeAspectRatio }

    var body: some View {
        ZStack {
            if let url = imageURL, let request = ArtworkImage.request(for: url) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else if state.error != nil {
                        Color.white.opacity(0.06)
                    } else {
                        SkeletonView()
                    }
                }
            } else {
                Color.white.opacity(0.06)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.landscapeCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
        .overlay {
            RoundedRectangle(
                cornerRadius: PelagicaTheme.landscapeCornerRadius + PelagicaTheme.cardFocusRingOutset,
                style: .continuous
            )
            .strokeBorder(PelagicaTheme.cardFocusRingColor, lineWidth: PelagicaTheme.cardFocusRingWidth)
            .padding(-PelagicaTheme.cardFocusRingOutset)
            .cardFocusRingHalo()
            .opacity(isFocused ? 1 : 0)
        }
        .scaleEffect(isFocused ? PelagicaTheme.cardFocusScale : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private var imageURL: URL? {
        CardArtworkPolicy.landscapeURL(
            for: item,
            client: client,
            width: width,
            displayScale: displayScale,
            aspectRatio: PelagicaTheme.landscapeAspectRatio
        )
    }
}
