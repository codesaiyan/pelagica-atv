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
            VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
                EpisodeArtworkImage(
                    episode: episode,
                    artworkURL: artworkURL,
                    width: width,
                    aspectRatio: aspectRatio,
                    progress: progress,
                    isFocused: isFocused,
                    leadingBadge: leadingBadge,
                    isBusy: isBusy
                )
                EpisodeArtworkCaption(
                    episode: episode,
                    width: width,
                    aspectRatio: aspectRatio,
                    isFocused: isFocused,
                    reduceMotion: reduceMotion
                )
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

    var leadingBadge: String? {
        guard isOnDeck else { return nil }
        return progress != nil ? DetailStrings.inProgress : DetailStrings.upNext
    }

    var isBusy: Bool {
        isUpdatingWatchStatus || isUpdatingFavoriteStatus
    }
}

/// Same footprint as an episode card, so switching seasons does not change the page height.
struct EpisodeSkeletonCard: View {
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
            RoundedRectangle(cornerRadius: MediaArtworkMetrics.compactCornerRadius, style: .continuous)
                .fill(.surfaceSubtle)
                .frame(width: width, height: width * 9 / 16)
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                SkeletonLine(font: .cardTitle, fraction: 0.7)
                SkeletonLine(font: .cardMetadata, fraction: 0.25)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}
