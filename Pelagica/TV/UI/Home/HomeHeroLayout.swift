//
//  HomeHeroLayout.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct HomeHeroLayout: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedItem: BaseItemDto?
    @State private var displayedKey: String?

    let heroMode: HomeHeroMode
    let currentSlide: BaseItemDto?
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

    var body: some View {
        GeometryReader { proxy in
            let isShowcase = heroMode == .showcase && currentSlide != nil
            let showsHint = ScrollHintPolicy.isHomeHintVisible(
                isShowcase: isShowcase,
                hasCurrentSlide: currentSlide != nil,
                hasRows: !rows.isEmpty
            )
            let shownItem = displayedItem
            let top = rowsTop(in: proxy, isShowcase: isShowcase)
            let screenWidth = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom

            ZStack(alignment: .topLeading) {
                if let shownItem {
                    HomeBackdropView(item: shownItem)
                        .id(displayedKey)
                        .transition(.opacity)
                        .frame(width: screenWidth, height: screenHeight)
                        .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                    HomeHeroScrim()
                        .frame(width: screenWidth, height: screenHeight)
                        .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
                }

                if let shownItem {
                    HomeHeroDetailsView(item: shownItem)
                        .id(displayedKey)
                        .transition(.opacity)
                        .frame(maxWidth: proxy.size.width * 0.60, alignment: .topLeading)
                        .frame(
                            maxHeight: top - (isShowcase ? Self.actionsHeight + LayoutSpacing.large : 24),
                            alignment: .bottomLeading
                        )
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
        .task(id: autoAdvanceKey) {
            await onAutoAdvance()
        }
    }

    private var targetItem: BaseItemDto? {
        let isShowcase = heroMode == .showcase && currentSlide != nil
        return isShowcase ? currentSlide : browsingItem ?? currentSlide
    }

    private var targetKey: String? {
        guard let item = targetItem else { return nil }
        let backdrop = HomeHeroArtwork.backdropURL(for: item, client: appState.client)?.absoluteString ?? "none"
        let logo = HomeHeroArtwork.logoURL(for: item, client: appState.client)?.absoluteString ?? "none"
        return "\(item.id ?? item.detailPrimaryLabel)|\(backdrop)|\(logo)"
    }

    private func updateDisplayedItem() async {
        guard let item = targetItem, let key = targetKey else {
            displayedItem = nil
            displayedKey = nil
            return
        }
        guard displayedKey != key else { return }
        await HomeHeroArtwork.preload(for: item, client: appState.client)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            displayedItem = item
            displayedKey = key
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

    private func rowsTop(in proxy: GeometryProxy, isShowcase: Bool) -> CGFloat {
        if isShowcase {
            return proxy.size.height * Self.showcaseRowsTop
        }
        // Rows of cards rise below the hero. Keep the top high enough for the hero copy.
        return max(proxy.size.height * 0.40, 240)
    }
}
