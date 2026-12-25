//
//  ItemDetailBody.swift
//  Pelagica
//

import CoreGraphics
import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct ItemDetailBody: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let model: ItemDetailModel
    let heroMedia: BaseItemDto
    let showsEpisodes: Bool
    @Binding var expandedSummaryMedia: BaseItemDto?
    var isPlayButtonFocused: FocusState<Bool>.Binding
    let onEpisodeFocus: (BaseItemDto) -> Void
    let onSeasonFocus: () -> Void

    @State private var displayedHero: DisplayedHero?
    @State private var scrollOffset: CGFloat = 0
    @State private var initialMarkerY: CGFloat?
    @State private var contentScrollPosition = ScrollPosition(edge: .top)
    @State private var contentEntryTarget: EntryTarget?
    @State private var contentEntryRequest = 0

    enum EntryTarget: Equatable {
        case season(String)
        case episode(String)
        case cast(String)
        case similar(String)
    }

    private nonisolated static let scrollSpace = "itemDetailScroll"
    /// Same action-band room as the home hero banner.
    private static let actionsHeight: CGFloat = 150
    /// The home hero drops 24 pt and then draws 6 pt page dots under its pills.
    /// The detail hero moves its copy and pills down by the same band so the
    /// gap from buttons to chevron matches the gap from dots to chevron.
    private static let heroDotsBand: CGFloat = LayoutSpacing.section + 6

    private struct DisplayedHero {
        let media: BaseItemDto
        let artworkKey: String
        let backdrop: CGImage?
        let logo: CGImage?
    }

    var body: some View {
        GeometryReader { proxy in
            let screenWidth = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let foldHeight = proxy.size.height + proxy.safeAreaInsets.bottom
            let hasSecondPage = showsEpisodes || !model.cast.isEmpty || !model.similarItems.isEmpty

            ZStack(alignment: .topLeading) {
                HomeBackdropView(backdrop: displayedHero?.backdrop, isLoading: displayedHero == nil)
                    .frame(width: screenWidth, height: screenHeight)
                    .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                if displayedHero != nil {
                    HomeHeroScrim()
                        .transition(.opacity)
                        .frame(width: screenWidth, height: screenHeight)
                        .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                        Color.clear
                            .frame(height: foldHeight)
                            .onGeometryChange(for: CGFloat.self) { viewProxy in
                                viewProxy.frame(in: .named(Self.scrollSpace)).minY
                            } action: { _, minY in
                                let start = initialMarkerY ?? minY
                                if initialMarkerY == nil {
                                    initialMarkerY = start
                                }
                                scrollOffset = max(0, start - minY)
                            }

                        if showsEpisodes {
                            ItemDetailEpisodesSection(
                                model: model,
                                client: appState.client,
                                entryTarget: contentEntryTarget,
                                entryRequest: contentEntryRequest,
                                onEpisodePlay: { episode in
                                    model.startPlayback(for: episode)
                                },
                                onEpisodePlayFromStart: { episode in
                                    model.startPlayback(for: episode, fromStart: true)
                                },
                                onEpisodeFocus: onEpisodeFocus,
                                onSeasonFocus: { _ in
                                    onSeasonFocus()
                                },
                                onSeasonBlur: { _ in },
                                onShowDetails: { episode in
                                    navigationCoordinator.openItem(episode)
                                }
                            )
                        }

                        DetailCastSection(
                            cast: model.cast,
                            isLoading: model.isLoading,
                            entryTarget: contentEntryTarget,
                            entryRequest: contentEntryRequest
                        ) { member in
                            guard let personID = member.personID else { return }
                            navigationCoordinator.openPerson(id: personID, name: member.name)
                        }

                        DetailRelatedHubsSection(
                            items: model.similarItems,
                            isLoading: model.isLoadingRelatedHubs,
                            errorMessage: model.relatedHubsErrorMessage,
                            client: appState.client,
                            entryTarget: contentEntryTarget,
                            entryRequest: contentEntryRequest
                        ) { item in
                            navigationCoordinator.openItem(item)
                        }
                    }
                    .padding(.bottom, LayoutSpacing.xLarge)
                }
                .scrollPosition($contentScrollPosition)
                .coordinateSpace(.named(Self.scrollSpace))

                heroPage(
                    proxy: proxy,
                    foldHeight: foldHeight,
                    showsChevron: hasSecondPage
                )
                .offset(y: -scrollOffset)
                .onMoveCommand { direction in
                    guard direction == .down else { return }
                    enterContent(foldHeight: foldHeight)
                }
            }
            .defaultFocus(isPlayButtonFocused, true)
        }
        .task(id: heroTargetKey) {
            await updateDisplayedHero()
        }
    }

    private var displayedMedia: BaseItemDto {
        guard let displayedHero else { return heroMedia }
        return displayedHero.media.id == heroMedia.id ? heroMedia : displayedHero.media
    }

    private var heroTargetKey: String {
        let urls = HeroArtwork.urls(for: heroMedia, client: appState.client, size: .detail)
        return "\(heroMedia.id ?? heroMedia.detailPrimaryLabel)|\(urls.key)"
    }

    private func updateDisplayedHero() async {
        let media = heroMedia
        let seriesItem = await resolveSeriesItem(for: media)
        guard !Task.isCancelled else { return }
        let urls = HeroArtwork.urls(
            for: media,
            seriesItem: seriesItem,
            client: appState.client,
            size: .detail
        )
        if let current = displayedHero, current.artworkKey == urls.key {
            guard current.media.id != media.id else { return }
            displayedHero = DisplayedHero(
                media: media,
                artworkKey: urls.key,
                backdrop: current.backdrop,
                logo: current.logo
            )
            return
        }
        let pair = await HeroArtwork.load(urls)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            displayedHero = DisplayedHero(
                media: media,
                artworkKey: urls.key,
                backdrop: pair.backdrop,
                logo: pair.logo
            )
        }
    }

    private func resolveSeriesItem(for item: BaseItemDto) async -> BaseItemDto? {
        guard item.type == .episode || item.type == .season else { return nil }
        if model.item.type == .series { return model.item }
        return await HeroArtwork.resolveSeriesItem(
            for: item,
            client: appState.client,
            userID: appState.currentUser?.id,
            serverKey: appState.activeProfile?.serverURL.absoluteString ?? "",
            mirror: appState.mirror
        )
    }

    private var firstContentTarget: EntryTarget? {
        if showsEpisodes {
            if model.item.type == .series {
                let season = model.seasons.first { $0.id != nil && $0.id == model.selectedSeasonID }
                    ?? model.seasons.first { $0.id != nil }
                if let id = season?.id { return .season(id) }
            }
            let episode = model.rowFocusEpisodeID.flatMap { model.episodes[id: $0] }
                ?? model.episodes.first { $0.id != nil }
            if let id = episode?.id { return .episode(id) }
        }
        if let member = model.cast.first(where: { $0.personID != nil }) {
            return .cast(member.id)
        }
        if let item = model.similarItems.first, let id = item.id {
            return .similar(id)
        }
        return nil
    }

    private func enterContent(foldHeight: CGFloat) {
        guard let target = firstContentTarget else { return }
        contentEntryTarget = target
        contentEntryRequest += 1
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
            contentScrollPosition.scrollTo(y: foldHeight)
        }
    }

    @ViewBuilder
    private func heroPage(
        proxy: GeometryProxy,
        foldHeight: CGFloat,
        showsChevron: Bool
    ) -> some View {
        let top = proxy.size.height
        let actionsTop = top - Self.actionsHeight + Self.heroDotsBand
        let detailsHeight = max(0, actionsTop - LayoutSpacing.large)
        let media = displayedMedia
        let summaryMedia = model.item.type == .series ? model.item : media
        let logo = displayedHero?.logo

        ZStack(alignment: .topLeading) {
            MediaHeroContentView(
                media: media,
                title: media.detailPrimaryLabel,
                logo: logo,
                facts: DetailFactsFormatter.facts(for: media),
                badges: model.heroBadges(for: media),
                summary: summaryMedia.overview,
                onExpandSummary: { expandedSummaryMedia = summaryMedia },
                // A series previews its seasons and episodes, which fill different lines.
                reservedLines: showsEpisodes ? [.secondaryLabel, .facts, .summary] : []
            )
            .frame(maxWidth: proxy.size.width * 0.60, alignment: .topLeading)
            .frame(width: proxy.size.width, height: detailsHeight, alignment: .bottomLeading)

            ItemDetailActionButtonsRow(
                model: model,
                media: media,
                isPlayButtonFocused: isPlayButtonFocused
            )
            .padding(.top, actionsTop)

            if showsChevron {
                ScrollHintChevron(isVisible: true)
                    .padding(.bottom, LayoutSpacing.xLarge)
                    .frame(width: proxy.size.width, height: foldHeight, alignment: .bottom)
            }
        }
        .frame(width: proxy.size.width, height: top, alignment: .topLeading)
    }
}
