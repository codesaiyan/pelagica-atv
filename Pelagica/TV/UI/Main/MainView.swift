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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            TabView(selection: tabSelection) {
                HomeTabView()
                    .tabItem { Label(Strings.Home.title, systemImage: "house.fill") }
                    .tag(MainTab.home)

                FavoritesView()
                    .tabItem { Label(Strings.Favorites.title, systemImage: "heart.fill") }
                    .tag(MainTab.favorites)

                SearchTabView()
                    .tabItem { Label(Strings.Common.search, systemImage: "magnifyingglass") }
                    .tag(MainTab.search)

                SettingsView()
                    .tabItem { Label(Strings.Settings.title, systemImage: "gearshape.fill") }
                    .tag(MainTab.settings)
            }
            // Menu is ours at every depth. The tab bar can take focus while a page is still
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
            Task { await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id) }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, let client = appState.client else { return }
            Task {
                await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id)
            }
        }
    }

    /// Re-choosing the open tab pops it to its root, so a pushed page never sits under the tab
    /// bar where Menu has nothing to pop and quits the app.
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
