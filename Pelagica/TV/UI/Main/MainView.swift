//
//  MainView.swift
//  Pelagica
//
//  The top-level tabs use the native SwiftUI sidebar setup.
//

import JellyfinAPI
import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState
    @State private var subtitleStyleStore = SubtitleStyleStore()
    @State private var navigationCoordinator = TabNavigationCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        TabView(selection: tabSelection) {
            Tab(Strings.Home.title, systemImage: "house.fill", value: MainTab.home) {
                HomeTabView()
            }

            Tab(Strings.Favorites.title, systemImage: "bookmark.fill", value: MainTab.favorites) {
                FavoritesView()
            }

            Tab(Strings.Common.search, systemImage: "magnifyingglass", value: MainTab.search, role: .search) {
                SearchTabView()
            }

            Tab(Strings.Settings.title, systemImage: "gearshape.fill", value: MainTab.settings) {
                SettingsView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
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
        .background(PelagicaBackground())
        .background {
            TabBarBackPressHandler(
                canGoBack: {
                    navigationCoordinator.playbackTarget == nil && selectedPathCanGoBack
                },
                goBack: {
                    goBackFromTabBar()
                }
            )
        }
        .environment(navigationCoordinator)
        .environment(subtitleStyleStore)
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

    private var selectedPathCanGoBack: Bool {
        switch navigationCoordinator.selectedTab {
        case .home: !navigationCoordinator.homePath.isEmpty
        case .favorites: !navigationCoordinator.favoritesPath.isEmpty
        case .search: !navigationCoordinator.searchPath.isEmpty
        case .settings: false
        }
    }

    /// Re-choosing the open tab pops it to its root.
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
            if navigationCoordinator.homePath.isEmpty {
                goBackToRoot()
            } else {
                navigationCoordinator.homePath.removeLast()
            }
        case .favorites:
            if navigationCoordinator.favoritesPath.isEmpty {
                goBackToRoot()
            } else {
                navigationCoordinator.favoritesPath.removeLast()
            }
        case .search:
            if navigationCoordinator.searchPath.isEmpty {
                navigationCoordinator.selectedTab = .home
            } else {
                navigationCoordinator.searchPath.removeLast()
            }
        case .settings:
            goBackToRoot()
        }
    }

    private func goBackFromTabBar() {
        switch navigationCoordinator.selectedTab {
        case .home:
            navigationCoordinator.homePath.removeLast()
        case .favorites:
            navigationCoordinator.favoritesPath.removeLast()
        case .search:
            navigationCoordinator.searchPath.removeLast()
        case .settings:
            break
        }
    }

    /// On a tab root, Menu goes to Home. On Home it stays there.
    private func goBackToRoot() {
        navigationCoordinator.selectedTab = .home
    }
}

#Preview {
    MainView()
        .environment(AppState())
}
