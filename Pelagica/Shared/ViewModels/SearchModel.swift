//
//  SearchModel.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

@MainActor
@Observable
final class SearchModel {
    var query = ""
    private(set) var results: IdentifiedArrayOf<BaseItemDto> = []
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let resultsCount = 25
    private let clock: any Clock<Duration>

    private var appState: AppState?

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    func bind(appState: AppState) {
        self.appState = appState
    }

    var hasNoResults: Bool {
        results.isEmpty
    }

    /// Runs the current query after a short debounce. Call from `.task(id: query)` so typing cancels it.
    /// An empty box shows nothing: a request without a search term returns unrelated items.
    func search() async {
        let term = SearchResultMapping.normalizedQuery(query)
        guard !term.isEmpty else {
            results = []
            errorMessage = nil
            isLoading = false
            return
        }

        try? await clock.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }

        results = []
        errorMessage = nil
        isLoading = true
        await searchJellyfin(term: term)
        isLoading = false
    }

    private func searchJellyfin(term: String) async {
        // Search always asks the server. No cache or mirror.
        guard let client = appState?.client else { return }
        do {
            // Hints are a small object per result. The heavier people, media, genre,
            // studio and artist parts are off, because no card shows them.
            let result = try await client.send(Paths.getSearchHints(parameters: .init(
                limit: resultsCount,
                userID: appState?.currentUser?.id,
                searchTerm: term,
                includeItemTypes: [.movie, .series],
                isIncludePeople: false,
                isIncludeMedia: false,
                isIncludeGenres: false,
                isIncludeStudios: false,
                isIncludeArtists: false
            ))).value
            guard !Task.isCancelled else { return }
            results = IdentifiedArray(validItems: SearchResultMapping.cardItems(from: result.searchHints ?? []))
        } catch {
            guard !Task.isCancelled else { return }
            if let urlError = error as? URLError, urlError.code == .cancelled { return }
            errorMessage = Strings.Search.errorOccurredWhileSearching
        }
    }

}
