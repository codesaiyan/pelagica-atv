//
//  ItemDetailBody.swift
//  Pelagica
//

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
    let rootLogoURL: URL?
    @Binding var expandedSummaryMedia: BaseItemDto?
    var isPlayButtonFocused: FocusState<Bool>.Binding
    let onEpisodeFocus: (BaseItemDto) -> Void
    let onSeasonFocus: () -> Void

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

    private static let scrollSpace = "itemDetailScroll"
    /// Same action-band room as the home hero banner.
    private static let actionsHeight: CGFloat = 150
    /// The home hero drops 24 pt and then draws 6 pt page dots under its pills.
    /// The detail hero moves its copy and pills down by the same band so the
    /// gap from buttons to chevron matches the gap from dots to chevron.
    private static let heroDotsBand: CGFloat = LayoutSpacing.section + 6

    var body: some View {
        GeometryReader { proxy in
            let screenWidth = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let foldHeight = proxy.size.height + proxy.safeAreaInsets.bottom
            let summaryMedia = model.item.type == .series ? model.item : heroMedia
            let hasSecondPage = showsEpisodes || !model.cast.isEmpty || !model.similarItems.isEmpty

            ZStack(alignment: .topLeading) {
                HomeBackdropView(item: heroMedia)
                    .frame(width: screenWidth, height: screenHeight)
                    .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                HomeHeroScrim()
                    .frame(width: screenWidth, height: screenHeight)
                    .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)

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
                    summaryMedia: summaryMedia,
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
        summaryMedia: BaseItemDto,
        showsChevron: Bool
    ) -> some View {
        let top = proxy.size.height
        let actionsTop = top - Self.actionsHeight + Self.heroDotsBand
        let detailsHeight = max(0, actionsTop - LayoutSpacing.large)

        ZStack(alignment: .topLeading) {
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
                summary: summaryMedia.overview,
                onExpandSummary: { expandedSummaryMedia = summaryMedia },
                // A series previews its seasons and episodes, which fill different lines.
                reservedLines: showsEpisodes ? [.secondaryLabel, .facts, .summary] : []
            )
            .frame(maxWidth: proxy.size.width * 0.60, alignment: .topLeading)
            .frame(width: proxy.size.width, height: detailsHeight, alignment: .bottomLeading)

            ItemDetailActionButtonsRow(
                model: model,
                media: heroMedia,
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
