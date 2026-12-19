//
//  FavoritesView.swift
//  Pelagica
//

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
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @StateObject private var model = FavoritesModel()

    var body: some View {
        NavigationStack(path: $navigationCoordinator.favoritesPath) {
            ZStack {
                PelagicaBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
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
                    .padding(.top, 30)
                    .padding(.bottom, 60)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: PelagicaTheme.rowHeadingSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, PelagicaTheme.screenInset)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        PosterCard(
                            item: item,
                            subtitle: subtitle(for: item),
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
                .padding(.vertical, 12)
            }
            .scrollClipDisabled()
            .focusSection()
        }
    }

    private func subtitle(for item: BaseItemDto) -> String {
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }
}

/// Every favorite of one type as a grid, using the same SwiftUI poster cards as Home.
struct FavoritesSeeAllView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale
    @StateObject private var model: LibraryItemsModel

    private let title: String

    init(route: FavoritesSeeAllRoute) {
        title = route.title
        _model = StateObject(wrappedValue: LibraryItemsModel(
            query: .favorites(type: BaseItemKind(rawValue: route.type) ?? .movie)
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 60)
                    .padding(.bottom, 32)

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
                    .padding(.bottom, 60)
                }
            }
        }
        .task {
            model.bind(appState: appState)
            await model.reload()
        }
    }

}

#Preview {
    FavoritesView()
        .environmentObject(AppState())
        .environmentObject(TabNavigationCoordinator())
}
