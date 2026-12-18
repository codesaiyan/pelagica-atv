//
//  MainView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct MainView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var subtitleStyleStore = SubtitleStyleStore()
    @StateObject private var navigationCoordinator = TabNavigationCoordinator()
    @State private var heroFocusToken = 0
    @State private var isTopBarFocused = false
    @State private var isHomeShowcase = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            ZStack(alignment: .top) {
                page
                TopNavBar(
                    selection: tabSelection,
                    onDown: { heroFocusToken += 1 },
                    onFocusChange: { isTopBarFocused = $0 }
                )
                // Hide the top bar while a detail page is pushed: it fades
                // out and rises 12 pt, takes no focus, and the page gets its top
                // space back.
                .opacity(isTopBarHidden ? 0 : 1)
                .offset(y: isTopBarHidden ? -PelagicaTheme.topBarHiddenOffset : 0)
                .disabled(isTopBarHidden || isHomeShowcase)
                .allowsHitTesting(!isTopBarHidden)
                .accessibilityHidden(isTopBarHidden)
                .animation(PelagicaTheme.topBarAnimation, value: isTopBarHidden)
            }
            // Menu is ours at every depth. The bar can take focus while a page is still
            // pushed, and a missing handler there lets Menu fall through to the system, which
            // quits the app.
            .onExitCommand(perform: handleExitCommand)
            .fullScreenCover(item: $navigationCoordinator.playbackTarget) { target in
                VideoPlayerView(target: target)
                    .ignoresSafeArea()
            }
            .onChange(of: appState.pendingDeepLink, initial: true) { _, link in
                guard let link else { return }
                appState.pendingDeepLink = nil
                Task { await navigationCoordinator.open(link, appState: appState) }
            }
        }
        .background(PelagicaBackground())
        .environmentObject(navigationCoordinator)
        .environmentObject(subtitleStyleStore)
        .task {
            guard let client = appState.client else { return }
            Task {
                // Non-critical: let the first frame draw before the preferences request.
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, let client = appState.client else { return }
            Task {
                await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id)
                appState.mirror.refresh()
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch navigationCoordinator.selectedTab {
        case .home:
            HomeTabView(
                heroFocusToken: heroFocusToken,
                isTopBarFocused: isTopBarFocused,
                onShowcaseChange: { isHomeShowcase = $0 }
            )
        case .favorites:
            FavoritesView()
                .padding(.top, isTopBarHidden ? 0 : PelagicaTheme.topBarContentTopInset)
        case .search:
            SearchTabView()
                .padding(.top, isTopBarHidden ? 0 : PelagicaTheme.topBarContentTopInset)
        case .settings:
            // Settings keeps the top inset on subpages.
            SettingsView()
                .padding(.top, PelagicaTheme.topBarContentTopInset)
        }
    }

    /// A pushed detail page hides the top bar.
    private var isTopBarHidden: Bool {
        switch navigationCoordinator.selectedTab {
        case .home: !navigationCoordinator.homePath.isEmpty
        case .favorites: !navigationCoordinator.favoritesPath.isEmpty
        case .search: !navigationCoordinator.searchPath.isEmpty
        case .settings: false
        }
    }

    /// Re-choosing the open tab pops it to its root, so a pushed page never sits under the bar
    /// where Menu has nothing to pop and quits the app.
    private var tabSelection: Binding<MainTab> {
        Binding(
            get: { navigationCoordinator.selectedTab },
            set: { tab in
                if tab == navigationCoordinator.selectedTab {
                    navigationCoordinator.popToRoot(tab)
                }
                navigationCoordinator.selectedTab = tab
            }
        )
    }

    /// Menu goes back one step: it pops the open page, else it goes to Home, else it stays put.
    private func handleExitCommand() {
        switch navigationCoordinator.selectedTab {
        case .home:
            if navigationCoordinator.homePath.isEmpty { goBackToRoot() } else { navigationCoordinator.homePath.removeLast() }
        case .favorites:
            if navigationCoordinator.favoritesPath.isEmpty { goBackToRoot() } else { navigationCoordinator.favoritesPath.removeLast() }
        case .search:
            if navigationCoordinator.searchPath.isEmpty { navigationCoordinator.selectedTab = .home } else { navigationCoordinator.searchPath.removeLast() }
        case .settings:
            goBackToRoot()
        }
    }

    /// On a tab root, Menu goes to Home. On Home it stays there.
    private func goBackToRoot() {
        navigationCoordinator.selectedTab = .home
    }
}

#Preview {
    MainView()
        .environmentObject(AppState())
}
