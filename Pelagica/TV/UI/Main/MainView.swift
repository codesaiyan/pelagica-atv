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
            TabView(selection: $navigationCoordinator.selectedTab) {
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
            // Menu is handled only on a tab's root page. On a pushed page the navigation stack
            // owns it, and any handler installed here would swallow the press and break the pop.
            // On a root page our handler does nothing on Home, so the app never closes.
            .onExitCommand(perform: isAtRoot ? { goBackToRoot() } : nil)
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

    private var isAtRoot: Bool {
        switch navigationCoordinator.selectedTab {
        case .home: return navigationCoordinator.homePath.isEmpty
        case .favorites: return navigationCoordinator.favoritesPath.isEmpty
        case .search: return navigationCoordinator.searchPath.isEmpty
        case .settings: return true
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
