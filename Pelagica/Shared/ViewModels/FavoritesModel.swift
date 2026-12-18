//
//  FavoritesModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

/// The first favorites of each type, for the two rows on the Favorites tab.
@MainActor
final class FavoritesModel: ObservableObject {
    @Published private(set) var movies: [BaseItemDto] = []
    @Published private(set) var shows: [BaseItemDto] = []
    @Published private(set) var movieHasMore = false
    @Published private(set) var showHasMore = false

    static let rowLimit = 10

    private var appState: AppState?

    func bind(appState: AppState) {
        self.appState = appState
    }

    func load() async {
        guard let client = appState?.client else { return }
        if let mirror = appState?.mirror {
            async let movieTask = mirror.favorites(type: BaseItemKind.movie.rawValue, limit: Self.rowLimit + 1)
            async let showTask = mirror.favorites(type: BaseItemKind.series.rawValue, limit: Self.rowLimit + 1)
            let (mirrorMovies, mirrorShows) = await (movieTask, showTask)
            if let mirrorMovies, let mirrorShows {
                movies = Array(mirrorMovies.prefix(Self.rowLimit))
                movieHasMore = mirrorMovies.count > Self.rowLimit
                shows = Array(mirrorShows.prefix(Self.rowLimit))
                showHasMore = mirrorShows.count > Self.rowLimit
                return
            }
        }
        async let moviePage = fetch(type: .movie, client: client)
        async let showPage = fetch(type: .series, client: client)
        let (movieItems, showItems) = await (moviePage, showPage)
        movies = Array(movieItems.prefix(Self.rowLimit))
        movieHasMore = movieItems.count > Self.rowLimit
        shows = Array(showItems.prefix(Self.rowLimit))
        showHasMore = showItems.count > Self.rowLimit
    }

    private func fetch(type: BaseItemKind, client: JellyfinClient) async -> [BaseItemDto] {
        let result = try? await client.send(Paths.getItems(parameters: .init(
            userID: appState?.currentUser?.id,
            limit: Self.rowLimit + 1,
            isRecursive: true,
            includeItemTypes: [type],
            filters: [.isFavorite],
            enableUserData: false,
            imageTypeLimit: 1,
            enableImageTypes: [.primary],
            enableTotalRecordCount: false
        ))).value
        return result?.items ?? []
    }
}
