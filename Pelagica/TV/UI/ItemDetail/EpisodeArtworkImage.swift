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
                    } else {
                        Color.clear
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
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
        }
        .frame(width: width)
        .clipped()
        .mediaArtworkStyle(.compact, borderColor: .white.opacity(0.05))
        .overlay {
            RoundedRectangle(cornerRadius: MediaArtworkMetrics.compactCornerRadius, style: .continuous)
                .strokeBorder(Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255), lineWidth: 5)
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.badgeBackground, in: Capsule(style: .continuous))
                    .padding(8)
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
                .padding(12)
                .accessibilityHidden(true)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .cardFocusStyle(isFocused: isFocused)
    }
}
