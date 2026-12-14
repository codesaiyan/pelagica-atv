//
//  LibrariesModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

@MainActor
final class LibrariesModel: ObservableObject {
    @Published private(set) var libraries: [BaseItemDto] = []
    @Published private(set) var errorMessage: String?

    private let supportedLibraryTypes: [CollectionType] = [.movies, .tvshows, .boxsets]

    func load(appState: AppState) async {
        guard let client = appState.client else { return }
        guard let views = await appState.userViews(client: client) else {
            errorMessage = "Couldn't load your libraries."
            return
        }
        libraries = views.filter {
            $0.collectionType != nil && supportedLibraryTypes.contains($0.collectionType!)
        }
        errorMessage = nil
    }
}
