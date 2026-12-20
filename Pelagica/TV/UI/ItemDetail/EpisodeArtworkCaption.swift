//
//  EpisodeArtworkCaption.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct EpisodeArtworkCaption: View {
    let episode: BaseItemDto
    let width: CGFloat
    let aspectRatio: CGFloat
    let isFocused: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
            Text(episode.detailEpisodeEyebrow)
                .eyebrowStyle()
                .foregroundStyle(.textTertiary)
                .opacity(isFocused ? 1 : 0.32 / 0.45)
                .lineLimit(1)
            Text(episode.name ?? "")
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
        }
        // Follows the bottom edge of the focused artwork so the lifted card does not cover its caption.
        .offset(y: isFocused && !reduceMotion ? (width / aspectRatio) * (CardFocusStyle.focusedScale - 1) / 2 : 0)
        .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: isFocused)
    }
}
