//
//  SearchModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

@MainActor
final class SearchModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var results: [BaseItemDto] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false

    private let resultsCount = 25

    private var appState: AppState?

    func bind(appState: AppState) {
        self.appState = appState
    }

    var hasNoResults: Bool {
        results.isEmpty
    }

    /// Runs the current query after a short debounce. Call from `.task(id: query)` so typing cancels it.
    /// An empty box shows nothing: a request without a search term returns unrelated items.
    func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            results = []
            errorMessage = nil
            isLoading = false
            return
        }

        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }

        results = []
        errorMessage = nil
        isLoading = true
        await searchJellyfin(term: term)
        isLoading = false
    }

    private func searchJellyfin(term: String) async {
        if let mirror = appState?.mirror, let local = await mirror.search(term: term, limit: resultsCount) {
            guard !Task.isCancelled else { return }
            results = local
            return
        }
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
            results = (result.searchHints ?? []).map(Self.cardItem(for:))
        } catch {
            guard !Task.isCancelled else { return }
            if let urlError = error as? URLError, urlError.code == .cancelled { return }
            errorMessage = Strings.Search.errorOccurredWhileSearching
        }
    }

    /// Only the fields a result card shows: id, name, type, poster tag and year.
    private static func cardItem(for hint: SearchHint) -> BaseItemDto {
        BaseItemDto(
            id: hint.itemID ?? hint.id,
            imageTags: hint.primaryImageTag.map { ["Primary": $0] },
            name: hint.name,
            productionYear: hint.productionYear,
            type: hint.type
        )
    }
}
