//
//  ItemDetailView.swift
//  Pelagica
//
//  The tvOS item detail page.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct ItemDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @State private var model: ItemDetailModel
    @State private var focusedMedia: BaseItemDto?
    @State private var contextualEpisodeID: String?
    @State private var settleTask: Task<Void, Never>?
    @State private var expandedSummaryMedia: BaseItemDto?
    @FocusState private var isPlayButtonFocused: Bool

    init(item: BaseItemDto, focusEpisode: BaseItemDto? = nil) {
        _model = State(wrappedValue: ItemDetailModel(item: item, focusEpisode: focusEpisode))
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.item.type == .boxSet {
                boxSetBody
            } else {
                detailBody
            }
        }
        .task {
            model.bind(appState: appState)
            if focusedMedia == nil {
                focusedMedia = model.item
            }
            await model.load()
        }
        .onAppear {
            if focusedMedia == nil {
                focusedMedia = model.item
            }
        }
        .onChange(of: model.item) { oldValue, newValue in
            if focusedMedia == nil || focusedMedia?.id == oldValue.id {
                focusedMedia = newValue
            }
        }
        .onChange(of: model.episodes) { _, episodes in
            guard let contextualEpisodeID else { return }
            if let refreshed = episodes[id: contextualEpisodeID] {
                focusedMedia = refreshed
            } else {
                self.contextualEpisodeID = nil
                if focusedMedia?.id == contextualEpisodeID {
                    focusedMedia = nil
                }
            }
        }
        .onChange(of: model.selectedSeasonID) {
            contextualEpisodeID = nil
        }
        .onDisappear {
            settleTask?.cancel()
        }
        .fullScreenCover(item: $model.playbackTarget) { target in
            VideoPlayerView(target: target)
                .ignoresSafeArea()
        }
        .onChange(of: model.playbackTarget == nil) { wasNilBefore, isNilNow in
            guard isNilNow, !wasNilBefore else { return }
            contextualEpisodeID = nil
            focusedMedia = model.item
            Task { await model.playbackEnded() }
        }
        .fullScreenCover(item: $expandedSummaryMedia) { media in
            DetailSummaryView(
                media: media,
                title: media.detailPrimaryLabel,
                logoURL: DetailArtwork.logoURL(for: media, client: appState.client, fallback: rootLogoURL),
                secondaryLabel: media.detailSecondaryLabel,
                facts: DetailFactsFormatter.facts(for: media),
                client: appState.client
            )
        }
        .alert(
            DetailStrings.watchErrorTitle,
            isPresented: Binding(
                get: { model.watchActionErrorMessage != nil },
                set: {
                    if !$0 { model.watchActionErrorMessage = nil }
                }
            )
        ) {
            Button(DetailStrings.done) { model.watchActionErrorMessage = nil }
        } message: {
            Text(model.watchActionErrorMessage ?? "")
        }
        .alert(
            DetailStrings.favoriteErrorTitle,
            isPresented: Binding(
                get: { model.favoriteActionErrorMessage != nil },
                set: {
                    if !$0 { model.favoriteActionErrorMessage = nil }
                }
            )
        ) {
            Button(DetailStrings.done) { model.favoriteActionErrorMessage = nil }
        } message: {
            Text(model.favoriteActionErrorMessage ?? "")
        }
    }

    /// A box set is a list of titles: no play button, no sort, 6 cards per row.
    private var boxSetBody: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: 0) {
                Text(model.item.name ?? Strings.Common.noTitle)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 60)
                    .padding(.bottom, 32)

                ScrollView {
                    PosterGrid(
                        items: model.boxSetItems,
                        isLoadingMore: model.isLoadingMoreBoxSetItems,
                        prefetchThreshold: 6,
                        client: appState.client,
                        displayScale: displayScale,
                        onSelect: { navigationCoordinator.openItem($0) },
                        onDisplay: { _, index in model.loadMoreBoxSetItemsIfNeeded(at: index) }
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, 60)
                }
            }
        }
    }

    private var detailBody: some View {
        GeometryReader { proxy in
            ZStack {
                MediaHeroBackgroundView(item: heroMedia, client: appState.client)

                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        MediaHeroContentView(
                            media: heroMedia,
                            title: heroMedia.detailPrimaryLabel,
                            logoURL: DetailArtwork.logoURL(
                                for: heroMedia,
                                client: appState.client,
                                fallback: rootLogoURL
                            ),
                            facts: DetailFactsFormatter.facts(for: heroMedia),
                            badges: model.heroBadges(for: heroMedia),
                            onExpandSummary: { expandedSummaryMedia = $0 },
                            // A series previews its seasons and episodes, which fill different lines.
                            reservedLines: showsEpisodes ? [.secondaryLabel, .facts, .summary] : []
                        )
                        .frame(maxWidth: proxy.size.width * 0.60, alignment: .leading)

                        buttonsRow

                        DetailTrackPickers(model: model)

                        if showsEpisodes {
                            ItemDetailEpisodesSection(
                                model: model,
                                client: appState.client,
                                onEpisodePlay: { episode in
                                    model.startPlayback(for: episode)
                                },
                                onEpisodePlayFromStart: { episode in
                                    model.startPlayback(for: episode, fromStart: true)
                                },
                                onEpisodeFocus: { episode in
                                    settle {
                                        contextualEpisodeID = episode.id
                                        focusedMedia = episode
                                        Task { await model.loadTracks(for: episode) }
                                    }
                                },
                                onSeasonFocus: { _ in
                                    settle {
                                        contextualEpisodeID = nil
                                        focusedMedia = nil
                                    }
                                },
                                onSeasonBlur: { _ in },
                                onShowDetails: { episode in
                                    navigationCoordinator.openItem(episode)
                                }
                            )
                        }

                        DetailCastSection(
                            cast: model.cast,
                            isLoading: model.isLoading
                        ) { member in
                            guard let personID = member.personID else { return }
                            navigationCoordinator.openPerson(id: personID, name: member.name)
                        }

                        DetailRelatedHubsSection(
                            items: model.similarItems,
                            isLoading: model.isLoadingRelatedHubs,
                            errorMessage: model.relatedHubsErrorMessage,
                            client: appState.client
                        ) { item in
                            navigationCoordinator.openItem(item)
                        }
                    }
                }
                .defaultFocus($isPlayButtonFocused, true)
            }
        }
    }

    private var contextualEpisode: BaseItemDto? {
        guard let contextualEpisodeID else { return nil }
        return model.episodes[id: contextualEpisodeID]
    }

    private var showsEpisodes: Bool {
        [.series, .season].contains(model.item.type)
    }

    private var heroMedia: BaseItemDto {
        contextualEpisode ?? focusedMedia ?? model.item
    }

    private var rootLogoURL: URL? {
        DetailArtwork.logoURL(for: model.item, client: appState.client)
    }

}

/// Icon of a compact action button beside Play. A fixed box keeps every icon the same size,
/// a little shorter than Play, whatever the glyph's own height.
private struct DetailRoundIcon: View {
    let systemImage: String
    var isLoading = false

    var body: some View {
        ZStack {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .opacity(isLoading ? 0 : 1)
            if isLoading {
                ProgressView()
                    .scaleEffect(0.5)
            }
        }
        .frame(width: 28, height: 28)
    }
}

private extension View {
    /// Compact action button beside Play; the system bordered style keeps the native tvOS focus lift.
    func detailActionButtonStyle() -> some View {
        buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
    }
}

#Preview {
    ItemDetailView(item: BaseItemDto(name: "Preview Item", overview: "A short preview overview."))
        .environment(AppState())
        .environment(TabNavigationCoordinator())
}

@MainActor
extension ItemDetailView {

    private func settle(_ update: @escaping @MainActor () -> Void) {
        settleTask?.cancel()
        settleTask = Task {
            try? await Task.sleep(for: Motion.heroFocusDelay)
            guard !Task.isCancelled else { return }
            update()
        }
    }

    // MARK: - Actions

    private var playButton: some View {
        Button {
            model.play()
        } label: {
            HStack(spacing: 12) {
                PlayProgressIcon(progress: model.playProgress)
                Text(model.playLabel)
                    .lineLimit(1)
                    .layoutPriority(1)
                if let remainingTime = model.playSubtitle {
                    Text(verbatim: "· \(remainingTime)")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .font(.facts.weight(.semibold))
            .padding(.horizontal, 12)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        // Kept enabled while a series resolves its next episode, so the initial focus can land on it.
        .focused($isPlayButtonFocused)
    }

    private var buttonsRow: some View {
        HStack(spacing: 16) {
            playButton

            if model.showsPlayFromStartButton {
                playFromStartButton
            }

            watchStatusButton

            if model.shouldShowFavoriteButton {
                favoriteButton
            }
        }
        // Full width so moving up from the right side of a rail below still lands on an action.
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private var playFromStartButton: some View {
        Button {
            model.playFromStart()
        } label: {
            HStack(spacing: 8) {
                DetailRoundIcon(systemImage: "arrow.counterclockwise")
                Text(DetailStrings.playFromStart)
            }
        }
        .detailActionButtonStyle()
    }

    private var watchStatusButton: some View {
        Button {
            if model.shouldShowBothWatchActions {
                Task { await model.setPlayed(model.item, played: true) }
            } else {
                model.toggleWatchStatus()
            }
        } label: {
            HStack(spacing: 8) {
                DetailRoundIcon(systemImage: model.watchActionIcon, isLoading: model.isUpdatingWatchStatus)
                Text(model.shouldShowBothWatchActions ? DetailStrings.markWatched : model.watchActionTitle)
            }
        }
        .detailActionButtonStyle()
        .disabled(model.isLoading || model.isUpdatingWatchStatus)
    }

    private var favoriteButton: some View {
        Button {
            model.toggleFavorite()
        } label: {
            HStack(spacing: 8) {
                DetailRoundIcon(
                    systemImage: model.favoriteActionIcon,
                    isLoading: model.isUpdatingFavorite(itemID: model.item.id)
                )
                Text(model.favoriteActionTitle)
            }
        }
        .detailActionButtonStyle()
        .disabled(model.isLoading || model.isUpdatingFavorite(itemID: model.item.id))
    }

}
