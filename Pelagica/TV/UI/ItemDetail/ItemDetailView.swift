//
//  ItemDetailView.swift
//  Pelagica
//
//  The tvOS item detail page.
//

import IdentifiedCollections
import JellyfinAPI
import LazyState
import SwiftUI

struct ItemDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @LazyState private var model: ItemDetailModel
    @State private var focusedMedia: BaseItemDto?
    @State private var contextualEpisodeID: String?
    @State private var settleTask: Task<Void, Never>?
    @State private var expandedSummaryMedia: BaseItemDto?
    @FocusState private var isPlayButtonFocused: Bool

    init(item: BaseItemDto, focusEpisode: BaseItemDto? = nil) {
        _model = LazyState { ItemDetailModel(item: item, focusEpisode: focusEpisode) }
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.item.type == .boxSet {
                ItemDetailBoxSetBody(model: model)
            } else {
                ItemDetailBody(
                    model: model,
                    heroMedia: heroMedia,
                    showsEpisodes: showsEpisodes,
                    expandedSummaryMedia: $expandedSummaryMedia,
                    isPlayButtonFocused: $isPlayButtonFocused,
                    onEpisodeFocus: { episode in
                        settle {
                            contextualEpisodeID = episode.id
                            focusedMedia = episode
                            model.applyTracksIfAvailable(for: episode)
                        }
                    },
                    onSeasonFocus: {
                        settle {
                            contextualEpisodeID = nil
                            focusedMedia = nil
                            model.applyTracksIfAvailable(for: model.item)
                        }
                    }
                )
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
                secondaryLabel: media.detailSecondaryLabel,
                facts: DetailFactsFormatter.facts(for: media),
                client: appState.client,
                seriesItem: summarySeriesItem(for: media)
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

    private func summarySeriesItem(for media: BaseItemDto) -> BaseItemDto? {
        if media.type == .series { return media }
        if model.item.type == .series { return model.item }
        return nil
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

}
