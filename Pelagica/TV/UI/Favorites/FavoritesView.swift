//
//  FavoritesView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// Two home-style rows: favorite movies and favorite shows. A row hides when empty.
struct FavoritesView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @State private var model = FavoritesModel()

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        NavigationStack(path: $navigationCoordinator.favoritesPath) {
            ZStack {
                PelagicaBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                        if !model.movies.isEmpty {
                            row(
                                title: Strings.Favorites.movies,
                                items: model.movies,
                                hasMore: model.movieHasMore,
                                type: .movie
                            )
                        }

                        if !model.shows.isEmpty {
                            row(
                                title: Strings.Favorites.shows,
                                items: model.shows,
                                hasMore: model.showHasMore,
                                type: .series
                            )
                        }
                    }
                    // Clear the floating bar, then keep the heading gap.
                    .padding(.top, PelagicaTheme.topBarContentTopInset)
                    .padding(.top, LayoutSpacing.large)
                    .padding(.bottom, LayoutSpacing.page)
                }
            }
            .navigationDestination(for: FavoritesSeeAllRoute.self) { route in
                FavoritesSeeAllView(route: route)
            }
            .pelagicaDestinations()
        }
        .onDisappear { navigationCoordinator.favoritesPath = NavigationPath() }
        // One load per visit: `.task(id:)` reruns only when Favorites becomes the selected tab,
        // and the task is cancelled when the tab changes or the view goes away.
        .task(id: navigationCoordinator.selectedTab) {
            guard navigationCoordinator.selectedTab == .favorites else { return }
            model.bind(appState: appState)
            await model.load()
        }
        .onChange(of: appState.mirror.revision) {
            guard navigationCoordinator.selectedTab == .favorites else { return }
            Task { await model.load() }
        }
    }

    @ViewBuilder
    private func row(title: String, items: [BaseItemDto], hasMore: Bool, type: BaseItemKind) -> some View {
        let route = hasMore
            ? FavoritesSeeAllRoute(title: title, type: type.rawValue)
            : nil
        VStack(alignment: .leading, spacing: LayoutSpacing.snug) {
            Text(title)
                .font(.rowHeading)
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, PelagicaTheme.screenInset)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                    ForEach(items.enumerated(), id: \.element.id) { _, item in
                        PosterCard(
                            item: item,
                            client: appState.client,
                            displayScale: displayScale,
                            onFocus: { _ in },
                            onSelect: { navigationCoordinator.openItem($0) }
                        )
                    }
                    if let route {
                        SeeAllCard {
                            navigationCoordinator.favoritesPath.append(route)
                        }
                    }
                }
                .padding(.horizontal, PelagicaTheme.screenInset)
                .padding(.vertical, LayoutSpacing.medium)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .focusSection()
        }
    }

}

#Preview {
    FavoritesView()
        .environment(AppState())
        .environment(TabNavigationCoordinator())
}
