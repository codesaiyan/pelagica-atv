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
    @State private var showcasePrefetcher = ImagePrefetcher(destination: .memoryCache, maxConcurrentRequestCount: 8)

    private static let autoAdvanceInterval: Duration = .seconds(8)

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        let stage = HomeStageVisibility.contentStage(
            isLoadingConfig: model.isLoadingConfig,
            hasRows: !rows.isEmpty,
            hasSlides: !slides.isEmpty,
            hasCurrentSlide: currentSlide != nil,
            hasBrowsingItem: browsingItem != nil
        )
        NavigationStack(path: $navigationCoordinator.homePath) {
            ZStack {
                PelagicaBackground()

                switch stage {
                case .loading:
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .rows:
                    HomeRowsView(
                        rows: rows,
                        leadingInset: contentLeading,
                        trailingInset: safeLeading,
                        rowSnapping: rowSnapping
                    )
                    .padding(.top, LayoutSpacing.topInset)
                    .padding(.bottom, LayoutSpacing.xLarge)
                case .hero:
                    HomeHeroLayout(
                        heroMode: heroMode,
                        currentSlide: currentSlide,
                        browsingItem: browsingItem,
                        rows: rows,
                        contentLeading: contentLeading,
                        safeLeading: safeLeading,
                        rowSnapping: rowSnapping,
                        mediaBarModel: mediaBarModel,
                        showFavoriteButton: model.mediaBarShowFavoriteButton,
                        itemCount: slides.count,
                        currentIndex: currentIndex,
                        focusedHeroButton: $focusedHeroButton,
                        autoAdvanceStartedAt: autoAdvanceStartedAt,
                        autoAdvanceKey: autoAdvanceKey,
                        onOpenDetails: { slide in navigationCoordinator.openItem(slide) },
                        onPrevious: { showSlide(at: currentIndex - 1) },
                        onAdvance: { showSlide(at: currentIndex + 1) },
                        onAutoAdvance: { await autoAdvance() }
                    )
                case .empty:
                    Text("Nothing to show")
                        .font(.heading)
                        .foregroundStyle(.secondary)
                }

                if model.serverUnreachable {
                    Text("The server is not answering. Some rows are missing.")
                        .font(.noticeText)
                        .foregroundStyle(.secondary)
                        .padding(.leading, contentLeading)
                        .padding(.top, LayoutSpacing.xLarge)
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
            showcasePrefetcher.stopPrefetching()
            navigationCoordinator.homePath = NavigationPath()
        }
        .onChange(of: appState.remoteControl.isPlaying) { _, isPlaying in
            showcasePrefetcher.isPaused = isPlaying
        }
        .task {
            model.bind(appState: appState)
            showcasePrefetcher.isPaused = appState.remoteControl.isPlaying
            await model.loadHome()
            prefetchShowcaseArtwork()
        }
        .onChange(of: appState.watchStateVersion) {
            Task { await model.refreshProgressRows() }
        }
        .onChange(of: appState.mirror.revision) {
            model.scheduleMirrorRefresh()
        }
        .onChange(of: slides.map(\.id)) { _, ids in
            if currentIndex >= ids.count {
                currentIndex = max(0, ids.count - 1)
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
                focusedHeroButton = .previous
            case .rightGuard:
                guard previous != .rightGuard else { return }
                showSlide(at: currentIndex + 1)
                focusedHeroButton = slides.count > 1 ? .next : .details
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
        let excluded = continueWatchingIDs
        return model.mediaBarItems.filter { item in
            guard let id = item.id else { return true }
            return !excluded.contains(id)
        }
    }

    /// Titles that already show in the Continue Watching row stay out of the home hero.
    private var continueWatchingIDs: Set<String> {
        var ids: Set<String> = []
        for row in rows {
            guard case .continueStyle = row.kind else { continue }
            for item in row.items {
                if let id = item.id { ids.insert(id) }
                if let seriesID = item.seriesID, !seriesID.isEmpty { ids.insert(seriesID) }
            }
        }
        return ids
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
        showcasePrefetcher.priority = .high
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

    private var autoAdvanceKey: HomeAutoAdvanceKey {
        HomeAutoAdvanceKey(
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

#Preview {
    HomeTabView()
        .environment(AppState())
        .environment(TabNavigationCoordinator())
}
