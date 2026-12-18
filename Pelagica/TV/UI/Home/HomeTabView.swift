//
//  HomeTabView.swift
//  Pelagica
//
//  Two modes. The carousel hero holds the screen until focus moves
//  into the rows, then the page becomes the showcase: the focused card's art and
//  details, with the rows pinned below them.
//

import JellyfinAPI
import SwiftUI

struct HomeTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator

    @StateObject private var model = HomeModel()
    @State private var isShowcase = false
    @State private var showcaseItem: BaseItemDto?
    @State private var showcaseRowTop: CGFloat?
    @State private var focusFirstRowToken = 0
    @State private var focusActiveRowToken = 0
    @State private var focusPlayToken = 0
    @State private var showcaseFocusWork: Task<Void, Never>?
    /// Leading safe-area inset of the page, so the hero copy aligns with the rows.
    @State private var safeLeading: CGFloat = 0
    /// Down from the top bar: hand focus to the hero action row.
    var heroFocusToken = 0

    var body: some View {
        NavigationStack(path: $navigationCoordinator.homePath) {
            ZStack(alignment: .topLeading) {
                PelagicaBackground()

                if model.isLoadingConfig {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.mediaBarItems.isEmpty {
                    ScrollView {
                        ShowcaseRowsView(rows: rows, isShowcase: false, leadingInset: safeLeading)
                            .padding(.top, 120)
                            .padding(.bottom, 60)
                    }
                } else {
                    Group {
                        HeroCarouselView(
                            items: model.mediaBarItems,
                            showFavoriteButton: model.mediaBarShowFavoriteButton,
                            onEnterShowcase: { enterShowcase() },
                            focusPlayToken: focusPlayToken,
                            isActive: !isShowcase,
                            leadingInset: safeLeading
                        )
                        .opacity(isShowcase ? 0 : 1)
                        .disabled(isShowcase)

                        if isShowcase, let showcaseItem {
                            ShowcaseHeroView(item: showcaseItem, rowTop: showcaseRowTop, leadingInset: safeLeading)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: isShowcase)

                    ShowcaseRowsView(
                        rows: rows,
                        isShowcase: isShowcase,
                        focusFirstToken: focusFirstRowToken,
                        focusActiveToken: focusActiveRowToken,
                        onItemFocused: { item in
                            if isShowcase {
                                focusShowcaseItem(item)
                            } else {
                                enterShowcase(with: item)
                            }
                        },
                        onRowTopChanged: { top in showcaseRowTop = top },
                        onExit: exitShowcase,
                        leadingInset: safeLeading
                    )
                }

                if model.serverUnreachable {
                    Text("The server is not answering. Some rows are missing.")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.leading, PelagicaTheme.screenInset)
                        .padding(.top, PelagicaTheme.topBarContentInset)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { safeLeading = $0 }
            .navigationDestination(for: HomeSeeAllRoute.self) { route in
                HomeSeeAllView(route: route)
            }
            .pelagicaDestinations()
        }
        .onDisappear {
            showcaseFocusWork?.cancel()
            showcaseFocusWork = nil
            navigationCoordinator.homePath = NavigationPath()
        }
        .task {
            model.bind(appState: appState)
            await model.loadHome()
        }
        .onChange(of: appState.watchStateVersion) {
            Task { await model.refreshProgressRows() }
        }
        .onChange(of: appState.mirror.revision) {
            Task { await model.mirrorDidUpdate() }
        }
        .onChange(of: heroFocusToken) { _, _ in
            if isShowcase {
                focusActiveRowToken += 1
            } else {
                focusPlayToken += 1
            }
        }
    }

    private var rows: [HomeRow] {
        model.slots.flatMap(\.rows).filter { !$0.isEmpty }
    }

    private func enterShowcase(with item: BaseItemDto? = nil) {
        guard !isShowcase, let target = item ?? rows.first?.items.first else { return }
        focusShowcaseItem(target, immediate: true)
        withAnimation(.easeInOut(duration: 0.25)) {
            isShowcase = true
        }
    }

    private func exitShowcase() {
        guard isShowcase else { return }
        showcaseFocusWork?.cancel()
        showcaseFocusWork = nil
        withAnimation(.easeInOut(duration: 0.25)) {
            isShowcase = false
        }
        focusPlayToken += 1
    }

    /// Focus changes settle before the showcase swaps its artwork and copy.
    private func focusShowcaseItem(_ item: BaseItemDto, immediate: Bool = false) {
        guard immediate || showcaseItem?.id != item.id else { return }
        showcaseFocusWork?.cancel()
        showcaseFocusWork = nil
        if immediate || showcaseItem == nil {
            showcaseItem = item
            return
        }
        showcaseFocusWork = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            showcaseItem = item
        }
    }
}

#Preview {
    HomeTabView()
        .environmentObject(AppState())
        .environmentObject(TabNavigationCoordinator())
}
