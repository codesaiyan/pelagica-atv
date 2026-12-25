//
//  EpisodeArtworkImage.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

struct EpisodeArtworkImage: View {
    let episode: BaseItemDto
    let artworkURL: URL?
    let width: CGFloat
    let aspectRatio: CGFloat
    let progress: Double?
    let isFocused: Bool
    let leadingBadge: String?
    let isBusy: Bool

    var body: some View {
        Group {
            if let request = ArtworkImage.request(for: artworkURL) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else if state.error != nil {
                        Color.clear
                    } else {
                        SkeletonView()
                    }
                }
            } else {
                Color.clear
            }
        }
        .frame(width: width, height: width / aspectRatio)
        .background(.surfaceSubtle)
        .overlay(alignment: .bottomLeading) {
            if let progress {
                CardProgressBar(progress: progress)
                    .padding(.horizontal, LayoutSpacing.close)
                    .padding(.bottom, LayoutSpacing.close)
            }
        }
        .frame(width: width)
        .clipped()
        .mediaArtworkStyle(.compact, borderColor: .white.opacity(0.05))
        .overlay {
            RoundedRectangle(
                cornerRadius: MediaArtworkMetrics.compactCornerRadius + PelagicaTheme.cardFocusRingOutset,
                style: .continuous
            )
            .strokeBorder(PelagicaTheme.cardFocusRingColor, lineWidth: PelagicaTheme.cardFocusRingWidth)
            .padding(-PelagicaTheme.cardFocusRingOutset)
            .cardFocusRingHalo()
            .opacity(isFocused ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .animation(.easeInOut(duration: 0.15), value: isFocused)
        }
        .overlay(alignment: .topTrailing) {
            if episode.detailIsPlayed {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
        .overlay(alignment: .topLeading) {
            if let leadingBadge {
                Text(leadingBadge)
                    .font(.badge)
                    .textCase(.uppercase)
                    .foregroundStyle(.textPrimary)
                    .padding(.horizontal, LayoutSpacing.close)
                    .padding(.vertical, LayoutSpacing.tight)
                    .background(.badgeBackground, in: Capsule(style: .continuous))
                    .padding(LayoutSpacing.snug)
            }
        }
        .overlay(alignment: .trailing) {
            if isFocused {
                Group {
                    if isBusy {
                        ProgressView()
                    } else {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                            .rotationEffect(.degrees(90))
                    }
                }
                .frame(width: 24, height: 24)
                .frame(width: 48, height: 48)
                .glassSurface(in: .circle)
                .padding(LayoutSpacing.medium)
                .accessibilityHidden(true)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .cardFocusStyle(isFocused: isFocused)
    }
}
