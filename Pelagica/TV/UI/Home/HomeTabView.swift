//
//  HomeTabView.swift
//  Pelagica
//
//  Home: one hero layout with showcase and browsing modes, native
//  row scrolling with row snapping, and shared card focus. Pelagica keeps the
//  hero action pills, card sizes, focus ring and home row data.
//

import Foundation
import IdentifiedCollections
import JellyfinAPI
import Nuke
import SwiftUI

struct HomeTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled

    @State private var model = HomeModel()
    @State private var mediaBarModel = MediaBarModel()
    @State private var focusModel = HomeFocusModel()
    @State private var rowSnapping = RowSnapping()
    @State private var heroMode: HomeHeroMode = .showcase
    @State private var currentIndex = 0
    @FocusState private var focusedHeroButton: HomeHeroButton?
    @State private var autoAdvanceRestart = 0
    @State private var autoAdvanceStartedAt: Date?
    @State private var isOnScreen = false
    @State private var safeLeading: CGFloat = 0
    @State private var heroLayoutSize: CGSize = .zero
    @State private var showcasePrefetcher = ImagePrefetcher(destination: .memoryCache)

    private static let autoAdvanceInterval: Duration = .seconds(8)
    private static let actionsHeight: CGFloat = 150
    private static let showcaseRowsTop: CGFloat = 0.85

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        NavigationStack(path: $navigationCoordinator.homePath) {
            ZStack {
                PelagicaBackground()

                if model.isLoadingConfig {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !rows.isEmpty, model.mediaBarItems.isEmpty {
                    HomeRowsView(
                        rows: rows,
                        leadingInset: contentLeading,
                        trailingInset: safeLeading,
                        rowSnapping: rowSnapping
                    )
                    .padding(.top, 100)
                    .padding(.bottom, 40)
                } else if currentSlide != nil || browsingItem != nil {
                    heroLayout
                } else {
                    Text("Nothing to show")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                if model.serverUnreachable {
                    Text("The server is not answering. Some rows are missing.")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.leading, contentLeading)
                        .padding(.top, 40)
                }
            }
            .background {
                CardFocusObserver {
                    setHeroMode(.browsing)
                }
            }
            .environment(focusModel)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { safeLeading = $0 }
            .navigationDestination(for: HomeSeeAllRoute.self) { route in
                HomeSeeAllView(route: route)
            }
            .pelagicaDestinations()
        }
        .onAppear {
            isOnScreen = true
        }
        .onDisappear {
            isOnScreen = false
            navigationCoordinator.homePath = NavigationPath()
        }
        .task {
            model.bind(appState: appState)
            await model.loadHome()
            prefetchShowcaseArtwork()
        }
        .onChange(of: appState.watchStateVersion) {
            Task { await model.refreshProgressRows() }
        }
        .onChange(of: appState.mirror.revision) {
            Task { await model.mirrorDidUpdate() }
        }
        .onChange(of: model.mediaBarItems.count) { _, count in
            if currentIndex >= count {
                currentIndex = max(0, count - 1)
            }
            prefetchShowcaseArtwork()
        }
        .onChange(of: currentSlide?.id, initial: true) { _, _ in
            mediaBarModel.bind(appState: appState)
            mediaBarModel.show(currentSlide)
        }
        .onChange(of: focusedHeroButton) { previous, button in
            switch button {
            case .leftGuard:
                guard previous != .leftGuard else { return }
                showSlide(at: currentIndex - 1)
                focusedHeroButton = .details
            case .rightGuard:
                guard previous != .rightGuard else { return }
                showSlide(at: currentIndex + 1)
                focusedHeroButton = model.mediaBarItems.count > 1 ? .next : .details
            case .some:
                autoAdvanceRestart += 1
                setHeroMode(.showcase)
            case .none:
                break
            }
        }
    }

    // MARK: - Data

    private var rows: IdentifiedArrayOf<HomeRow> {
        IdentifiedArray(deduplicating: model.slots.flatMap(\.rows).filter { !$0.isEmpty })
    }

    private var slides: [BaseItemDto] {
        model.mediaBarItems
    }

    private var currentSlide: BaseItemDto? {
        slides.indices.contains(currentIndex) ? slides[currentIndex] : slides.first
    }

    private var contentLeading: CGFloat {
        safeLeading
    }

    private func prefetchShowcaseArtwork() {
        let requests = HomeHeroArtwork.prefetchRequests(for: slides, client: appState.client)
        showcasePrefetcher.stopPrefetching()
        guard !requests.isEmpty else { return }
        showcasePrefetcher.priority = .normal
        showcasePrefetcher.startPrefetching(with: requests)
    }

    private var visibleRowItemIDs: Set<String> {
        Set(rows.flatMap(\.items).compactMap(\.id))
    }

    /// The card that the browsing hero should show: the focused card, else the first row item.
    private var browsingItem: BaseItemDto? {
        if let focused = focusModel.focusedItem, let id = focused.id, visibleRowItemIDs.contains(id) {
            return focused
        }
        return rows.first?.items.first
    }

    // MARK: - Hero layout

    private var heroLayout: some View {
        let isShowcase = heroMode == .showcase && currentSlide != nil
        let shownItem = isShowcase ? currentSlide : browsingItem ?? currentSlide
        let top = rowsTop(height: heroLayoutSize.height, isShowcase: isShowcase)

        return ZStack(alignment: .topLeading) {
                if let shownItem {
                    HomeBackdropView(item: shownItem)
                    HomeHeroScrim()
                }

                if let shownItem {
                    HomeHeroDetailsView(item: shownItem, showsProgress: isShowcase)
                        .frame(maxWidth: heroLayoutSize.width * 0.60, alignment: .topLeading)
                        .frame(
                            maxHeight: top - (isShowcase ? Self.actionsHeight + 80 : 24),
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
                    rowSnapping: rowSnapping
                )
                .frame(height: heroLayoutSize.height - rowsTop(height: heroLayoutSize.height, isShowcase: false))
                .focusSection()
                .padding(.top, top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { heroLayoutSize = $0 }
        .defaultFocus($focusedHeroButton, .details)
        .task(id: autoAdvanceKey) {
            await autoAdvance()
        }
    }

    private func heroActions(slide: BaseItemDto, isShowcase: Bool) -> some View {
        HomeHeroActionsView(
            model: mediaBarModel,
            showFavoriteButton: model.mediaBarShowFavoriteButton,
            itemCount: model.mediaBarItems.count,
            currentIndex: currentIndex,
            focusedButton: $focusedHeroButton,
            autoAdvanceStartedAt: autoAdvanceStartedAt,
            onOpenDetails: {
                navigationCoordinator.openItem(slide)
            },
            onAdvance: {
                showSlide(at: currentIndex + 1)
            }
        )
        // A mask, not opacity: the pills still take focus while hidden in browsing.
        .mask {
            Rectangle()
                .padding(-80)
                .opacity(isShowcase ? 1 : 0)
        }
        .accessibilityHidden(!isShowcase)
    }

    private func rowsTop(height: CGFloat, isShowcase: Bool) -> CGFloat {
        if isShowcase {
            return height * Self.showcaseRowsTop
        }
        // Rows of cards rise below the hero. Keep the top high enough for the hero copy.
        return max(height * 0.40, 240)
    }

    // MARK: - Slides and modes

    private func setHeroMode(_ mode: HomeHeroMode) {
        guard heroMode != mode, mode == .browsing || currentSlide != nil else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) {
            heroMode = mode
        }
    }

    private func showSlide(at index: Int) {
        guard !slides.isEmpty else { return }
        let wrapped = (index % slides.count + slides.count) % slides.count
        currentIndex = wrapped
        autoAdvanceRestart += 1
    }

    private struct AutoAdvanceKey: Equatable {
        let slideID: String?
        let index: Int
        let mode: HomeHeroMode
        let restart: Int
        let isActive: Bool
    }

    private var autoAdvanceKey: AutoAdvanceKey {
        AutoAdvanceKey(
            slideID: currentSlide?.id,
            index: currentIndex,
            mode: heroMode,
            restart: autoAdvanceRestart,
            isActive: isOnScreen && scenePhase == .active && !reduceMotion && !isVoiceOverEnabled && slides.count > 1
        )
    }

    private func autoAdvance() async {
        guard autoAdvanceKey.isActive, heroMode == .showcase, slides.count > 1 else {
            autoAdvanceStartedAt = nil
            return
        }
        autoAdvanceStartedAt = Date()
        try? await Task.sleep(for: Self.autoAdvanceInterval)
        guard !Task.isCancelled else { return }
        showSlide(at: currentIndex + 1)
    }
}

/// Reads `cardFocusCount` apart from the home body, so focus moves along a row do not redraw the home.
private struct CardFocusObserver: View {
    @Environment(HomeFocusModel.self) private var focusModel
    let onCardFocus: () -> Void

    var body: some View {
        Color.clear
            .onChange(of: focusModel.cardFocusCount) {
                onCardFocus()
            }
    }
}

#Preview {
    HomeTabView()
        .environment(AppState())
        .environment(TabNavigationCoordinator())
}
