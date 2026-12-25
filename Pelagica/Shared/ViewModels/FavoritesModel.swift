//
//  FavoritesModel.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI
import Observation

/// The first favorites of each type, for the two rows on the Favorites tab.
@MainActor
@Observable
final class FavoritesModel {
    private(set) var movies: [BaseItemDto] = []
    private(set) var shows: [BaseItemDto] = []
    private(set) var movieHasMore = false
    private(set) var showHasMore = false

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
                apply(movies: FavoritesRowSlice.slice(mirrorMovies, limit: Self.rowLimit),
                      shows: FavoritesRowSlice.slice(mirrorShows, limit: Self.rowLimit))
                return
            }
        }
        async let moviePage = fetch(type: .movie, client: client)
        async let showPage = fetch(type: .series, client: client)
        let (movieItems, showItems) = await (moviePage, showPage)
        apply(movies: FavoritesRowSlice.slice(movieItems, limit: Self.rowLimit),
              shows: FavoritesRowSlice.slice(showItems, limit: Self.rowLimit))
    }

    private func apply(movies movieSlice: FavoritesRowSlice.Result, shows showSlice: FavoritesRowSlice.Result) {
        movies = movieSlice.items
        movieHasMore = movieSlice.hasMore
        shows = showSlice.items
        showHasMore = showSlice.hasMore
    }

    private func fetch(type: BaseItemKind, client: JellyfinClient) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        let result = try? await client.send(Paths.userItems(userID: userID, parameters: .init(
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
