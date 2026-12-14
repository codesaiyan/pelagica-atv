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

    @StateObject private var model = FavoritesModel()

    var body: some View {
        NavigationStack(path: $navigationCoordinator.favoritesPath) {
            ZStack {
                PelagicaBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        Text(Strings.Favorites.title)
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 60)
                            .padding(.top, 60)

                        if !model.movies.isEmpty {
                            row(
                                title: Strings.Favorites.movies,
                                items: model.movies,
                                total: model.movieTotal,
                                type: .movie
                            )
                        }

                        if !model.shows.isEmpty {
                            row(
                                title: Strings.Favorites.shows,
                                items: model.shows,
                                total: model.showTotal,
                                type: .series
                            )
                        }
                    }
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

    private func row(title: String, items: [BaseItemDto], total: Int, type: BaseItemKind) -> some View {
        HomeSectionRow(title: title) {
            ForEach(items) { item in
                ItemCard(item: item)
                    .frame(width: 280)
            }

            if total > FavoritesModel.rowLimit {
                HomeSeeAllCard(route: FavoritesSeeAllRoute(title: title, type: type.rawValue))
                    .frame(width: 280)
            }
        }
    }
}

/// Every favorite of one type as a grid, 6 cards per row.
struct FavoritesSeeAllView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var model: LibraryItemsModel

    private let title: String
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 40), count: 6)

    init(route: FavoritesSeeAllRoute) {
        title = route.title
        _model = StateObject(wrappedValue: LibraryItemsModel(
            query: .favorites(type: BaseItemKind(rawValue: route.type) ?? .movie)
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text(title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    LazyVGrid(columns: columns, spacing: 60) {
                        ForEach(model.items) { item in
                            ItemCard(item: item)
                                .onAppear { model.loadMoreIfNeeded(current: item) }
                        }

                        if model.isLoadingMore {
                            ForEach(0..<model.prefetchThreshold, id: \.self) { _ in
                                SkeletonView()
                                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                    .focusSection()
                }
                .padding(60)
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
