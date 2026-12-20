//
//  EpisodeArtworkCard.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

// MARK: - Episode card

struct EpisodeArtworkCard: View {
    let episode: BaseItemDto
    let artworkURL: URL?
    let width: CGFloat
    let progress: Double?
    let isOnDeck: Bool
    let isUpdatingWatchStatus: Bool
    let isUpdatingFavoriteStatus: Bool
    let isFavorite: Bool
    let onPlay: () -> Void
    let onPlayFromStart: () -> Void
    let onMarkWatched: () -> Void
    let onMarkUnwatched: () -> Void
    let onToggleWatchStatus: () -> Void
    let onToggleFavorite: () -> Void
    let onShowDetails: () -> Void
    let onFocus: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @FocusState var isFocused: Bool

    let aspectRatio: CGFloat = 16 / 9

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 16) {
                artwork
                caption
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(PlainActionButtonStyle())
        .focused($isFocused)
        .focusEffectDisabled()
        .contextMenu {
            Button(action: onShowDetails) {
                Label(DetailStrings.showDetails, systemImage: "info.circle")
            }

            if progress != nil {
                Button(action: onPlayFromStart) {
                    Label(DetailStrings.playFromStart, systemImage: "arrow.counterclockwise")
                }
            }

            if progress != nil {
                Button(action: onMarkWatched) {
                    Label(DetailStrings.markWatched, systemImage: "checkmark.circle")
                }
                .disabled(isUpdatingWatchStatus)

                Button(action: onMarkUnwatched) {
                    Label(DetailStrings.markUnwatched, systemImage: "checkmark.circle.fill")
                }
                .disabled(isUpdatingWatchStatus)
            } else {
                Button(action: onToggleWatchStatus) {
                    Label(
                        episode.detailIsPlayed ? DetailStrings.markUnwatched : DetailStrings.markWatched,
                        systemImage: episode.detailIsPlayed ? "checkmark.circle.fill" : "checkmark.circle"
                    )
                }
                .disabled(isUpdatingWatchStatus)
            }

            Button(action: onToggleFavorite) {
                Label(
                    isFavorite ? DetailStrings.removeFavorite : DetailStrings.addFavorite,
                    systemImage: isFavorite ? "heart.fill" : "heart"
                )
            }
            .disabled(isUpdatingFavoriteStatus)
        }
        .onPlayPauseCommand(perform: onPlay)
        .animation(Motion.focus, value: isFocused)
        .onChange(of: isFocused) { _, focused in
            if focused {
                onFocus()
            }
        }
    }

    var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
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

    var leadingBadge: String? {
        guard isOnDeck else { return nil }
        return progress != nil ? DetailStrings.inProgress : DetailStrings.upNext
    }

    var isBusy: Bool {
        isUpdatingWatchStatus || isUpdatingFavoriteStatus
    }

    var artwork: some View {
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

/// Same footprint as an episode card, so switching seasons does not change the page height.
struct EpisodeSkeletonCard: View {
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: MediaArtworkMetrics.compactCornerRadius, style: .continuous)
                .fill(.surfaceSubtle)
                .frame(width: width, height: width * 9 / 16)
            VStack(alignment: .leading, spacing: 4) {
                SkeletonLine(font: .cardTitle, fraction: 0.7)
                SkeletonLine(font: .cardMetadata, fraction: 0.25)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}
