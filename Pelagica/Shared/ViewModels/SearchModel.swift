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
        guard let client = appState?.client else { return }
        do {
            let result = try await client.send(Paths.getItems(parameters: .init(
                userID: appState?.currentUser?.id,
                locationTypes: [LocationType.fileSystem],
                limit: resultsCount,
                isRecursive: true,
                searchTerm: term,
                fields: [.overview, .parentID],
                includeItemTypes: [.movie, .series],
                enableUserData: true,
            ))).value
            guard !Task.isCancelled else { return }
            results = result.items ?? []
        } catch {
            guard !Task.isCancelled else { return }
            if let urlError = error as? URLError, urlError.code == .cancelled { return }
            errorMessage = Strings.Search.errorOccurredWhileSearching
        }
    }
}
