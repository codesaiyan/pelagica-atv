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
    @Published private(set) var movieTotal = 0
    @Published private(set) var showTotal = 0

    static let rowLimit = 10

    private var appState: AppState?

    func bind(appState: AppState) {
        self.appState = appState
    }

    func load() async {
        guard let client = appState?.client else { return }
        async let moviePage = fetch(type: .movie, client: client)
        async let showPage = fetch(type: .series, client: client)
        let (movieResult, showResult) = await (moviePage, showPage)
        movies = movieResult?.items ?? []
        movieTotal = movieResult?.totalRecordCount ?? movies.count
        shows = showResult?.items ?? []
        showTotal = showResult?.totalRecordCount ?? shows.count
    }

    private func fetch(type: BaseItemKind, client: JellyfinClient) async -> BaseItemDtoQueryResult? {
        try? await client.send(Paths.getItems(parameters: .init(
            userID: appState?.currentUser?.id,
            limit: Self.rowLimit,
            isRecursive: true,
            includeItemTypes: [type],
            filters: [.isFavorite],
            enableUserData: false,
            imageTypeLimit: 1,
            enableImageTypes: [.primary]
        ))).value
    }
}
