//
//  HomeHeroLayout.swift
//  Pelagica
//

import CoreGraphics
import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct HomeHeroLayout: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayed: DisplayedHero?
    @State private var activeRowTitleOffset: CGFloat?

    let heroMode: HomeHeroMode
    let currentSlide: BaseItemDto?
    let nextSlide: BaseItemDto?
    let browsingItem: BaseItemDto?
    let rows: IdentifiedArrayOf<HomeRow>
    let contentLeading: CGFloat
    let safeLeading: CGFloat
    let rowSnapping: RowSnapping
    let rowsFocusRequest: Int
    let mediaBarModel: MediaBarModel
    let showFavoriteButton: Bool
    let itemCount: Int
    let currentIndex: Int
    var focusedHeroButton: FocusState<HomeHeroButton?>.Binding
    let autoAdvanceStartedAt: Date?
    let autoAdvanceKey: HomeAutoAdvanceKey
    let onOpenDetails: (BaseItemDto) -> Void
    let onPrevious: () -> Void
    let onAdvance: () -> Void
    let onEnterRows: () -> Void
    let onAutoAdvance: @MainActor () async -> Void

    private static let actionsHeight: CGFloat = 150
    private static let showcaseRowsTop: CGFloat = 1.0

    private struct DisplayedHero {
        let item: BaseItemDto
        let seriesItem: BaseItemDto?
        let artworkKey: String
        let backdrop: CGImage?
        let logo: CGImage?
    }

    var body: some View {
        GeometryReader { proxy in
            let isShowcase = heroMode == .showcase && currentSlide != nil
            let showsHint = ScrollHintPolicy.isHomeHintVisible(
                isShowcase: isShowcase,
                hasCurrentSlide: currentSlide != nil,
                hasRows: !rows.isEmpty
            )
            let shown = displayed
            let top = rowsTop(in: proxy, isShowcase: isShowcase)
            let detailsBottom = detailsBottom(isShowcase: isShowcase, top: top, shown: shown)
            let screenWidth = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom

            ZStack(alignment: .topLeading) {
                if let shown {
                    HomeBackdropView(backdrop: shown.backdrop)
                        .id(shown.artworkKey)
                        .transition(.opacity)
                        .frame(width: screenWidth, height: screenHeight)
                        .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                    HomeHeroScrim()
                        .frame(width: screenWidth, height: screenHeight)
                        .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                }

                if let shown {
                    HomeHeroDetailsView(item: shown.item, seriesItem: shown.seriesItem, logo: shown.logo)
                        .id(shown.item.id ?? shown.item.detailPrimaryLabel)
                        .transition(.opacity)
                        .frame(maxWidth: proxy.size.width * 0.60, alignment: .topLeading)
                        .frame(maxHeight: detailsBottom, alignment: .bottomLeading)
                        .padding(.leading, contentLeading)
                }

                if let slide = currentSlide {
                    heroActions(slide: slide, isShowcase: isShowcase)
                        .padding(.leading, contentLeading)
                        .padding(.top, top - Self.actionsHeight)
                }

                HomeRowsView(
                    rows: rows,
                    leadingInset: contentLeading,
                    trailingInset: safeLeading,
                    rowSnapping: rowSnapping,
                    activeRowTitleOffset: $activeRowTitleOffset,
                    focusFirstCardRequest: rowsFocusRequest
                )
                .frame(height: proxy.size.height - rowsTop(in: proxy, isShowcase: false))
                .focusSection()
                .padding(.top, top + (isShowcase ? proxy.safeAreaInsets.bottom : 0))

                if showsHint {
                    ScrollHintChevron(isVisible: true)
                        .padding(.bottom, LayoutSpacing.xLarge)
                        .frame(
                            width: proxy.size.width,
                            height: proxy.size.height + proxy.safeAreaInsets.bottom,
                            alignment: .bottom
                        )
                }
            }
        }
        .defaultFocus(focusedHeroButton, .details)
        .task(id: targetKey) {
            await updateDisplayedItem()
        }
        .task(id: showcaseWarmItem(currentSlide: currentSlide, displayed: displayed, nextSlide: nextSlide)
            .map { $0.id ?? $0.detailPrimaryLabel }) {
            guard let item = showcaseWarmItem(
                currentSlide: currentSlide,
                displayed: displayed,
                nextSlide: nextSlide
            ) else { return }
            await HeroArtwork.warm(
                for: item,
                client: appState.client,
                userID: appState.currentUser?.id,
                serverKey: appState.activeProfile?.serverURL.absoluteString ?? "",
                mirror: appState.mirror
            )
        }
        .task(id: autoAdvanceKey) {
            await onAutoAdvance()
        }
    }

    private var targetItem: BaseItemDto? {
        let isShowcase = heroMode == .showcase && currentSlide != nil
        return isShowcase ? currentSlide : browsingItem ?? currentSlide
    }

    /// The next slide to warm, only once the current showcase pair is on screen.
    private func showcaseWarmItem(
        currentSlide: BaseItemDto?,
        displayed: DisplayedHero?,
        nextSlide: BaseItemDto?
    ) -> BaseItemDto? {
        guard heroMode == .showcase,
              let currentSlide,
              let displayed,
              let nextSlide,
              let currentID = currentSlide.id,
              let displayedID = displayed.item.id,
              displayedID == currentID else { return nil }
        return nextSlide
    }

    private var targetKey: String? {
        guard let item = targetItem else { return nil }
        let urls = HeroArtwork.urls(for: item, client: appState.client, size: .home)
        return "\(item.id ?? item.detailPrimaryLabel)|\(urls.key)"
    }

    private func updateDisplayedItem() async {
        guard let item = targetItem else {
            displayed = nil
            return
        }
        let seriesItem = await HeroArtwork.resolveSeriesItem(
            for: item,
            client: appState.client,
            userID: appState.currentUser?.id,
            serverKey: appState.activeProfile?.serverURL.absoluteString ?? "",
            mirror: appState.mirror
        )
        guard !Task.isCancelled else { return }
        let urls = HeroArtwork.urls(
            for: item,
            seriesItem: seriesItem,
            client: appState.client,
            size: .home
        )
        if let current = displayed, current.artworkKey == urls.key {
            guard current.item.id != item.id || current.seriesItem?.id != seriesItem?.id else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                displayed = DisplayedHero(
                    item: item,
                    seriesItem: seriesItem,
                    artworkKey: urls.key,
                    backdrop: current.backdrop,
                    logo: current.logo
                )
            }
            return
        }
        let pair = await HeroArtwork.load(urls)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            displayed = DisplayedHero(
                item: item,
                seriesItem: seriesItem,
                artworkKey: urls.key,
                backdrop: pair.backdrop,
                logo: pair.logo
            )
        }
    }

    private func heroActions(slide: BaseItemDto, isShowcase: Bool) -> some View {
        HomeHeroActionsView(
            model: mediaBarModel,
            showFavoriteButton: showFavoriteButton,
            itemCount: itemCount,
            currentIndex: currentIndex,
            focusedButton: focusedHeroButton,
            autoAdvanceStartedAt: autoAdvanceStartedAt,
            onOpenDetails: {
                onOpenDetails(slide)
            },
            onPrevious: onPrevious,
            onAdvance: onAdvance,
            onMoveDown: onEnterRows
        )
        // A mask, not opacity: the pills still take focus while hidden in browsing.
        .mask {
            Rectangle()
                .padding(-LayoutSpacing.screenEdge)
                .opacity(isShowcase ? 1 : 0)
        }
        .accessibilityHidden(!isShowcase)
    }

    private func detailsBottom(isShowcase: Bool, top: CGFloat, shown: DisplayedHero?) -> CGFloat {
        var bottom: CGFloat
        if isShowcase {
            bottom = top - (Self.actionsHeight + LayoutSpacing.large)
        } else {
            // Same gap as showcase: the metadata line sits four line breaks above the row title.
            bottom = top + (activeRowTitleOffset ?? 0) - LayoutSpacing.large
        }
        guard let shown, !displayedHasTagline(shown) else { return bottom }
        return bottom + LayoutSpacing.large
    }

    private func displayedHasTagline(_ shown: DisplayedHero) -> Bool {
        let detailsItem = shown.item.type == .episode ? (shown.seriesItem ?? shown.item) : shown.item
        return !HomeHeroText.taglines(for: detailsItem).isEmpty
    }

    private func rowsTop(in proxy: GeometryProxy, isShowcase: Bool) -> CGFloat {
        if isShowcase {
            return proxy.size.height * Self.showcaseRowsTop
        }
        // One row page sits in the lower control zone. Keep room for the hero copy
        // above and the row's focus ring below.
        return max(proxy.size.height * 0.35, 240)
    }
}
