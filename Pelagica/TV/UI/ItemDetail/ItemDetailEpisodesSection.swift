//
//  ItemDetailEpisodesSection.swift
//  Pelagica
//
//  Season pills and the episode rail for the tvOS detail page.
//

import IdentifiedCollections
import JellyfinAPI
import NukeUI
import SwiftUI

struct ItemDetailEpisodesSection: View {
    let model: ItemDetailModel
    let client: JellyfinClient?

    let onEpisodePlay: (BaseItemDto) -> Void
    let onEpisodePlayFromStart: (BaseItemDto) -> Void
    let onEpisodeFocus: (BaseItemDto) -> Void
    let onSeasonFocus: (BaseItemDto) -> Void
    let onSeasonBlur: (BaseItemDto) -> Void
    let onShowDetails: (BaseItemDto) -> Void

    @State private var hasHandledInitialEpisodePosition = false
    @State private var hasUserSelectedSeason = false
    @State private var lastFocusedEpisodeID: String?
    @State private var hasBrowsedEpisodes = false
    @State private var episodeScrollPosition = ScrollPosition()

    private let episodeWidth = PelagicaTheme.continueWatchingWidth
    private let episodeSpacing: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.large) {
            // A season page lists its own episodes only.
            if model.item.type == .series {
                seasonSelector
            }
            episodesRow
        }
    }

    // MARK: - Seasons

    @ViewBuilder
    private var seasonSelector: some View {
        if let error = model.seasonsErrorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        } else if model.isLoadingSeasons || model.isLoading, model.seasons.isEmpty {
            HStack(spacing: LayoutSpacing.snug) {
                ProgressView()
                Text(DetailStrings.loadingSeasons)
                    .foregroundStyle(.secondary)
            }
        } else if model.seasons.isEmpty {
            Text(DetailStrings.noSeasons)
                .foregroundStyle(.secondary)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: LayoutMetrics.chipSpacing) {
                    ForEach(model.seasons.enumerated(), id: \.element.id) { _, season in
                        SeasonPillButton(
                            title: seasonTitle(season),
                            progress: season.detailStartedSeasonProgress,
                            isSelected: season.id == model.selectedSeasonID,
                            onSelect: {
                                if season.id != model.selectedSeasonID {
                                    hasUserSelectedSeason = true
                                }
                                Task { await model.selectSeason(id: season.id ?? "") }
                            },
                            onFocus: { onSeasonFocus(season) },
                            onBlur: { onSeasonBlur(season) }
                        )
                    }
                }
                .padding(.vertical, LayoutSpacing.tight)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .focusSection()
        }
    }

    private func seasonTitle(_ season: BaseItemDto) -> String {
        if let name = season.name, !name.isEmpty {
            return name
        }
        if let index = season.indexNumber {
            return "\(DetailStrings.seasonTitle) \(index)"
        }
        return DetailStrings.seasonTitle
    }

    // MARK: - Episodes

    @ViewBuilder
    private var episodesRow: some View {
        if let error = model.episodesErrorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        } else if model.isLoadingEpisodes || model.isLoading, model.episodes.isEmpty {
            HStack(alignment: .top, spacing: episodeSpacing) {
                ForEach(0 ..< 4, id: \.self) { _ in
                    EpisodeSkeletonCard(width: episodeWidth)
                }
            }
            .padding(.vertical, LayoutSpacing.regular)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(DetailStrings.loadingEpisodes))
        } else if model.episodes.isEmpty {
            Text(DetailStrings.noEpisodes)
                .foregroundStyle(.secondary)
        } else {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: episodeSpacing) {
                    ForEach(model.episodes) { episode in
                        EpisodeArtworkCard(
                            episode: episode,
                            artworkURL: DetailArtwork.episodeURL(for: episode, client: client),
                            width: episodeWidth,
                            progress: episode.detailProgress,
                            isOnDeck: model.nextEpisode?.id == episode.id,
                            isUpdatingWatchStatus: model.isUpdatingPlayed(itemID: episode.id),
                            isUpdatingFavoriteStatus: model.isUpdatingFavorite(itemID: episode.id),
                            isFavorite: model.isFavorite(for: episode),
                            onPlay: { onEpisodePlay(episode) },
                            onPlayFromStart: { onEpisodePlayFromStart(episode) },
                            onMarkWatched: { Task { await model.setPlayed(episode, played: true) } },
                            onMarkUnwatched: { Task { await model.setPlayed(episode, played: false) } },
                            onToggleWatchStatus: {
                                Task { await model.setPlayed(episode, played: !episode.detailIsPlayed) }
                            },
                            onToggleFavorite: { Task { await model.toggleFavorite(for: episode) } },
                            onShowDetails: { onShowDetails(episode) },
                            onFocus: {
                                if let lastFocusedEpisodeID, lastFocusedEpisodeID != episode.id {
                                    hasBrowsedEpisodes = true
                                }
                                lastFocusedEpisodeID = episode.id
                                onEpisodeFocus(episode)
                            }
                        )
                        .id(episode.id)
                    }
                }
                .padding(.vertical, LayoutSpacing.medium)
                .padding(.vertical, LayoutSpacing.tight)
            }
            .scrollPosition($episodeScrollPosition)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .task(id: EpisodePositionTrigger(
                episodeIDs: model.episodes.compactMap(\.id),
                primaryEpisodeID: model.rowFocusEpisodeID,
                isLoading: model.isLoading
            )) {
                await positionOnDeckEpisodeIfNeeded()
            }
            .focusSection()
        }
    }

    private struct EpisodePositionTrigger: Equatable {
        let episodeIDs: [String]
        let primaryEpisodeID: String?
        let isLoading: Bool
    }

    @MainActor
    private func positionOnDeckEpisodeIfNeeded() async {
        guard !hasHandledInitialEpisodePosition, !hasUserSelectedSeason, !hasBrowsedEpisodes, !model.isLoading
        else { return }
        hasHandledInitialEpisodePosition = true

        guard let primaryEpisodeID = model.rowFocusEpisodeID,
              model.episodes[id: primaryEpisodeID] != nil else { return }

        await Task.yield()

        guard !Task.isCancelled, !hasUserSelectedSeason, !hasBrowsedEpisodes,
              model.rowFocusEpisodeID == primaryEpisodeID,
              model.episodes[id: primaryEpisodeID] != nil else { return }

        episodeScrollPosition.scrollTo(id: primaryEpisodeID, anchor: .leading)
    }
}

// MARK: - Season pill

struct SeasonPillButton: View {
    let title: String
    var progress: EpisodeProgress?
    let isSelected: Bool
    let onSelect: () -> Void
    var onFocus: () -> Void = {}
    var onBlur: () -> Void = {}

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: LayoutSpacing.close) {
                if let progress {
                    SeasonProgressIndicator(progress: progress)
                }
                Text(title)
            }
            .chipAppearance(isSelected: isSelected, isFocused: isFocused)
        }
        .buttonStyle(PlainActionButtonStyle())
        .focused($isFocused)
        .focusEffectDisabled()
        .onChange(of: isFocused) { _, focused in
            if focused {
                onFocus()
            } else {
                onBlur()
            }
        }
        .onPlayPauseCommand(perform: onSelect)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .seasonProgressAccessibility(progress)
    }
}

/// Ring of the episodes watched in a season, turned into a checkmark once all
/// are watched. It takes the chip's foreground so it stays readable on a selected chip.
struct SeasonProgressIndicator: View {
    let progress: EpisodeProgress

    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 20
    private let lineWidth: CGFloat = 3

    var body: some View {
        Group {
            if progress.isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .scaledToFit()
            } else {
                ZStack {
                    AnyShape(.circle)
                        .stroke(.foreground.opacity(0.3), lineWidth: lineWidth)
                    AnyShape(.circle)
                        .trim(from: 0, to: progress.fraction)
                        .stroke(.foreground, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(lineWidth / 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension View {
    @ViewBuilder
    func seasonProgressAccessibility(_ progress: EpisodeProgress?) -> some View {
        if let progress {
            accessibilityValue(DetailStrings.seasonProgress(watched: progress.watched, total: progress.total))
        } else {
            self
        }
    }
}
