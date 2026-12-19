//
//  ItemDetailEpisodesSection.swift
//  Pelagica
//
//  Season pills and the episode rail from Strimr's tvOS detail page.
//

import JellyfinAPI
import NukeUI
import SwiftUI

struct ItemDetailEpisodesSection: View {
    @ObservedObject var model: ItemDetailModel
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

    private let episodeWidth = PelagicaTheme.continueWatchingWidth
    private let episodeSpacing: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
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
            HStack(spacing: 8) {
                ProgressView()
                Text(DetailStrings.loadingSeasons)
                    .foregroundStyle(.secondary)
            }
        } else if model.seasons.isEmpty {
            Text(DetailStrings.noSeasons)
                .foregroundStyle(.secondary)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LayoutMetrics.chipSpacing) {
                    ForEach(Array(model.seasons.enumerated()), id: \.offset) { _, season in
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
                .padding(.vertical, 4)
            }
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
            .padding(.vertical, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(DetailStrings.loadingEpisodes))
        } else if model.episodes.isEmpty {
            Text(DetailStrings.noEpisodes)
                .foregroundStyle(.secondary)
        } else {
            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: episodeSpacing) {
                        ForEach(Array(model.episodes.enumerated()), id: \.offset) { _, episode in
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
                    .padding(.vertical, 12)
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
                .task(id: EpisodePositionTrigger(
                    episodeIDs: model.episodes.compactMap(\.id),
                    primaryEpisodeID: model.rowFocusEpisodeID,
                    isLoading: model.isLoading
                )) {
                    await positionOnDeckEpisodeIfNeeded(using: scrollProxy)
                }
                .focusSection()
            }
        }
    }

    private struct EpisodePositionTrigger: Equatable {
        let episodeIDs: [String]
        let primaryEpisodeID: String?
        let isLoading: Bool
    }

    @MainActor
    private func positionOnDeckEpisodeIfNeeded(using scrollProxy: ScrollViewProxy) async {
        guard !hasHandledInitialEpisodePosition, !hasUserSelectedSeason, !hasBrowsedEpisodes, !model.isLoading
        else { return }
        hasHandledInitialEpisodePosition = true

        guard let primaryEpisodeID = model.rowFocusEpisodeID,
              model.episodes.contains(where: { $0.id == primaryEpisodeID }) else { return }

        await Task.yield()

        guard !Task.isCancelled, !hasUserSelectedSeason, !hasBrowsedEpisodes,
              model.rowFocusEpisodeID == primaryEpisodeID,
              model.episodes.contains(where: { $0.id == primaryEpisodeID }) else { return }

        scrollProxy.scrollTo(primaryEpisodeID, anchor: .leading)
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
        HStack(spacing: 10) {
            if let progress {
                SeasonProgressIndicator(progress: progress)
            }
            Text(title)
        }
        .chipAppearance(isSelected: isSelected, isFocused: isFocused)
        .focusable()
        .focused($isFocused)
        .onChange(of: isFocused) { _, focused in
            if focused {
                onFocus()
            } else {
                onBlur()
            }
        }
        .onPlayPauseCommand(perform: onSelect)
        .onTapGesture(perform: onSelect)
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
                    Circle()
                        .stroke(.foreground.opacity(0.3), lineWidth: lineWidth)
                    Circle()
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

// MARK: - Episode card

private struct EpisodeArtworkCard: View {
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private let aspectRatio: CGFloat = 16 / 9

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            artwork
            caption
        }
        .frame(width: width, alignment: .leading)
    }

    private var caption: some View {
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

    private var leadingBadge: String? {
        guard isOnDeck else { return nil }
        return progress != nil ? DetailStrings.inProgress : DetailStrings.upNext
    }

    private var isBusy: Bool {
        isUpdatingWatchStatus || isUpdatingFavoriteStatus
    }

    private var artwork: some View {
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
                Image(systemName: "checkmark")
                    .padding(6)
                    .background(.badgeBackground, in: Circle())
                    .font(.badge)
                    .foregroundStyle(.textPrimary)
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                    .padding(8)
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
        .focusable()
        .focused($isFocused)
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
                .glassSurface(in: Circle())
                .padding(12)
                .accessibilityHidden(true)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .cardFocusStyle(isFocused: isFocused)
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
        .onTapGesture(perform: onPlay)
        .animation(Motion.focus, value: isFocused)
        .onChange(of: isFocused) { _, focused in
            if focused {
                onFocus()
            }
        }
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
