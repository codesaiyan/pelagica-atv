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
