//
//  ItemDetailView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @StateObject private var model: ItemDetailModel

    @Namespace private var heroNamespace
    @Namespace private var seasonsNamespace
    @Namespace private var episodesNamespace
    @FocusState private var isPlayButtonFocused: Bool
    @FocusState private var focusedEpisodeID: String?
    @State private var showingVersions = false

    init(item: BaseItemDto, focusEpisode: BaseItemDto? = nil) {
        _model = StateObject(wrappedValue: ItemDetailModel(item: item, focusEpisode: focusEpisode))
    }

    var body: some View {
        Group {
            if model.item.type == .boxSet {
                boxSetBody
            } else {
                detailBody
            }
        }
        .task {
            model.bind(appState: appState)
            await model.load()
        }
        .fullScreenCover(item: $model.playbackTarget) { target in
            VideoPlayerView(target: target)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showingVersions) {
            VersionPickerView(
                versions: model.versions,
                selectedID: model.selectedVersionID
            ) { source in
                model.selectedVersionID = source.id
            }
        }
        .onChange(of: model.playbackTarget == nil) { wasNilBefore, isNilNow in
            guard isNilNow, !wasNilBefore else { return }
            Task { await model.playbackEnded() }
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

                TVPosterGrid(
                    items: model.boxSetItems,
                    isLoadingMore: model.isLoadingMoreBoxSetItems,
                    prefetchThreshold: 6,
                    client: appState.client,
                    displayScale: displayScale,
                    onSelect: { navigationCoordinator.openItem($0) },
                    onDisplay: { model.loadMoreBoxSetItemsIfNeeded(current: $0) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var detailBody: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                pageBackdrop

                ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    heroSection(height: proxy.size.height * 0.86)
                        .focusScope(heroNamespace)
                        .focusSection()

                    if model.item.type == .series {
                        ItemDetailEpisodesSection(
                            seasons: model.seasons,
                            selectedSeasonID: $model.selectedSeasonID,
                            episodes: model.episodes,
                            seasonsNamespace: seasonsNamespace,
                            episodesNamespace: episodesNamespace,
                            focusEpisodeID: model.rowFocusEpisodeID,
                            pendingFocusEpisodeID: model.pendingFocusEpisodeID,
                            playTargetEpisodeID: model.playTargetEpisodeID,
                            focusedEpisodeID: $focusedEpisodeID,
                            onFocusHandled: model.clearPendingFocusEpisode,
                            onPlayEpisode: model.startPlayback,
                            onTogglePlayed: model.togglePlayed,
                            onSelectSeason: { await model.loadEpisodes(seasonID: $0) }
                        )
                    }

                    if let people = model.item.people, !people.isEmpty {
                        ItemDetailsPeopleSection(people: people)
                    }

                    if !model.collectionItems.isEmpty {
                        ItemDetailCollectionsSection(collectionItems: model.collectionItems)
                    }

                    if !model.similarItems.isEmpty {
                        ItemDetailSimilarSection(items: model.similarItems)
                    }
                }
                .padding(.bottom, 60)
                }
            }
            .ignoresSafeArea()
        }
    }

    private var pageBackdrop: some View {
        ItemDetailBackdrop(item: model.item)
    }

    private func heroSection(height: CGFloat) -> some View {
        ItemDetailHeroSection(
            item: model.item,
            height: height,
            isFavorite: model.isFavorite,
            isTogglingFavorite: model.isTogglingFavorite,
            isPlayed: model.isPlayed,
            isTogglingPlayed: model.isTogglingPlayed,
            playLabel: model.playLabel,
            playProgress: model.playProgress,
            playSubtitle: model.playSubtitle,
            // Movies and episodes are the items that play directly; series and box sets play a child.
            showsVersionButton: model.item.type == .movie || model.item.type == .episode,
            onShowVersions: showVersions,
            namespace: heroNamespace,
            isPlayButtonFocused: $isPlayButtonFocused,
            onPlay: model.play,
            onToggleFavorite: model.toggleFavorite,
            onTogglePlayed: model.toggleItemPlayed
        )
    }

    /// Fetches the versions on the first press only, then opens the picker.
    private func showVersions() {
        guard !model.isLoadingVersions else { return }
        Task {
            await model.loadVersionsIfNeeded()
            if model.versions.count > 1 { showingVersions = true }
        }
    }

}

#Preview {
    ItemDetailView(item: BaseItemDto(name: "Preview Item", overview: "A short preview overview."))
        .environmentObject(AppState())
}
