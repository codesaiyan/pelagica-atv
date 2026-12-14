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
    @AppStorage(Translations.languageDefaultsKey) private var languageOverride: String?

    var body: some View {
        Group {
            TabView(selection: $navigationCoordinator.selectedTab) {
                HomeTabView()
                    .tabItem { Label(i18n.t("home:title"), systemImage: "house.fill") }
                    .tag(MainTab.home)

                LibraryView()
                    .tabItem { Label(i18n.t("library:title"), systemImage: "books.vertical.fill") }
                    .tag(MainTab.library)

                SearchTabView()
                    .tabItem { Label(i18n.t("search"), systemImage: "magnifyingglass") }
                    .tag(MainTab.search)

                SettingsView()
                    .tabItem { Label(i18n.t("settings:title"), systemImage: "gearshape.fill") }
                    .tag(MainTab.settings)
            }
            .id(languageOverride)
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
}

#Preview {
    MainView()
        .environmentObject(AppState())
}
