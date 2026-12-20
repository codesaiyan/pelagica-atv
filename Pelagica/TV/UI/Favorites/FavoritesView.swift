//
//  FavoritesView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// Route for the "See All" card of a favorites row.
struct FavoritesSeeAllRoute: Hashable {
    let title: String
    /// Raw value, since `BaseItemKind` is not `Hashable`.
    let type: String
}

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
        // One load per visit: the tab is built before it is shown, so `.task` would fetch twice.
        .onChange(of: navigationCoordinator.selectedTab, initial: true) { _, tab in
            guard tab == .favorites else { return }
            model.bind(appState: appState)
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

/// Every favorite of one type as a grid, using the same SwiftUI poster cards as Home.
struct FavoritesSeeAllView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigation
    @Environment(\.displayScale) private var displayScale
    @State private var model: LibraryItemsModel

    private let title: String

    init(route: FavoritesSeeAllRoute) {
        title = route.title
        _model = State(wrappedValue: LibraryItemsModel(
            query: .favorites(type: BaseItemKind(rawValue: route.type) ?? .movie)
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                Text(title)
                    .font(.screenTitle)
                    .foregroundStyle(.white)
                    .padding(.top, LayoutSpacing.page)
                    .padding(.bottom, LayoutSpacing.large)

                ScrollView {
                    PosterGrid(
                        items: model.items,
                        isLoadingMore: model.isLoadingMore,
                        prefetchThreshold: model.prefetchThreshold,
                        client: appState.client,
                        displayScale: displayScale,
                        onSelect: { navigation.openItem($0) },
                        onDisplay: { _, index in model.loadMoreIfNeeded(at: index) }
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, LayoutSpacing.page)
                }
            }
        }
        .task {
            model.bind(appState: appState)
            model.displayScale = displayScale
            await model.reload()
        }
    }

}

#Preview {
    FavoritesView()
        .environment(AppState())
        .environment(TabNavigationCoordinator())
}
