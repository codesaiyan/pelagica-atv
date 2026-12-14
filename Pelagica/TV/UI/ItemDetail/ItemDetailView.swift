//
//  ItemDetailView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailView: View {
    @EnvironmentObject private var appState: AppState

    @StateObject private var model: ItemDetailModel

    @Namespace private var heroNamespace
    @Namespace private var seasonsNamespace
    @Namespace private var episodesNamespace
    @Namespace private var similarNamespace
    @FocusState private var isPlayButtonFocused: Bool
    @FocusState private var focusedEpisodeID: String?
    @State private var showingVersions = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 40), count: 6)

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

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text(model.item.name ?? Strings.Common.noTitle)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    LazyVGrid(columns: columns, spacing: 60) {
                        ForEach(model.boxSetItems) { item in
                            ItemCard(item: item)
                                .onAppear { model.loadMoreBoxSetItemsIfNeeded(current: item) }
                        }

                        if model.isLoadingMoreBoxSetItems {
                            ForEach(0..<6, id: \.self) { _ in
                                SkeletonView()
                                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                    .focusSection()
                }
                .padding(60)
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
                        ItemDetailSimilarSection(items: model.similarItems, namespace: similarNamespace)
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
