//
//  MainView.swift
//  Pelagica
//
//  Top-level navigation uses a floating top bar with focus handoff and
//  full-screen pushed pages.
//

import JellyfinAPI
import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState
    @State private var subtitleStyleStore = SubtitleStyleStore()
    @State private var navigationCoordinator = TabNavigationCoordinator()
    @State private var heroEntryRequest = 0
    @FocusState private var focusedTopBarItem: TopNavBar.FocusItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var scenePhaseTask: Task<Void, Never>?

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        ZStack(alignment: .top) {
            page
            TopNavBar(
                selection: tabSelection,
                focusedItem: $focusedTopBarItem,
                profileURL: ProfileArtwork.userImageURL(user: appState.currentUser, client: appState.client),
                profileName: appState.currentUser?.name ?? Strings.Sidebar.unknownUser,
                onSelectProfile: { appState.switchProfile() },
                onMoveDown: {
                    guard navigationCoordinator.selectedTab == .home else { return }
                    heroEntryRequest += 1
                }
            )
            // A pushed page hides the bar: it fades out and rises, takes no
            // focus, and the page keeps the full screen.
            .opacity(isTopBarHidden ? 0 : 1)
            .offset(
                y: isTopBarHidden && !reduceMotion ? -PelagicaTheme.topBarHiddenOffset : 0
            )
            .disabled(isTopBarHidden)
            .allowsHitTesting(!isTopBarHidden)
            .accessibilityHidden(isTopBarHidden)
            .animation(reduceMotion ? nil : PelagicaTheme.topBarAnimation, value: isTopBarHidden)
        }
        .onExitCommand(perform: handleExitCommand)
        .onChange(of: isTopBarHidden) { _, hidden in
            if hidden { focusedTopBarItem = nil }
        }
        .fullScreenCover(item: $navigationCoordinator.playbackTarget) { target in
            VideoPlayerView(target: target)
                .ignoresSafeArea()
        }
        .background(PelagicaBackground())
        .environment(navigationCoordinator)
        .environment(subtitleStyleStore)
        .task {
            guard let client = appState.client else { return }
            // Non-critical: let the first frame draw before the preferences request.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id)
        }
        .onChange(of: scenePhase) { _, newPhase in
            scenePhaseTask?.cancel()
            if newPhase == .active, let client = appState.client {
                scenePhaseTask = Task {
                    await subtitleStyleStore.load(client: client, userID: appState.currentUser?.id)
                    guard !Task.isCancelled else { return }
                    await appState.mirror.resumeSync()
                }
            } else if newPhase != .active {
                scenePhaseTask = Task {
                    await appState.mirror.pauseSyncAndDrain()
                }
            }
        }
        .onDisappear {
            scenePhaseTask?.cancel()
        }
    }

    @ViewBuilder
    private var page: some View {
        switch navigationCoordinator.selectedTab {
        case .home:
            HomeTabView(heroEntryRequest: heroEntryRequest)
        case .favorites:
            FavoritesView()
        case .search:
            // Native search places its field at the top, so the whole stack
            // clears the floating bar at the root.
            SearchTabView()
                .padding(.top, isTopBarHidden ? LayoutSpacing.none : PelagicaTheme.topBarContentTopInset)
        case .settings:
            SettingsView()
        }
    }

    /// A pushed page hides the top bar.
    private var isTopBarHidden: Bool {
        navigationCoordinator.hasPushedPage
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

    /// Menu pops a pushed page, returns focus to the top bar, then goes Home.
    private func handleExitCommand() {
        if navigationCoordinator.popCurrentPath() { return }

        guard focusedTopBarItem != nil else {
            focusedTopBarItem = .tab(navigationCoordinator.selectedTab)
            return
        }

        guard navigationCoordinator.selectedTab != .home else { return }
        goBackToRoot()
    }

    /// On a tab root, Menu goes to Home. On Home it stays there.
    private func goBackToRoot() {
        let topBarFocused = focusedTopBarItem != nil
        navigationCoordinator.selectedTab = .home
        if topBarFocused {
            focusedTopBarItem = .tab(.home)
        }
    }
}

#Preview {
    MainView()
        .environment(AppState())
}
