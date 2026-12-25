//
//  MediaBarModel.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Observation

@MainActor
@Observable
final class MediaBarModel {
    private(set) var isFavorite = false
    private(set) var isTogglingFavorite = false

    private var item: BaseItemDto?
    private var appState: AppState?

    func bind(appState: AppState) {
        self.appState = appState
    }

    func show(_ item: BaseItemDto?) {
        self.item = item
        isFavorite = item?.userData?.isFavorite ?? false
    }

    func toggleFavorite() {
        guard let client = appState?.client, let id = item?.id,
              let userID = appState?.currentUser?.id, !isTogglingFavorite else { return }
        let newValue = !isFavorite
        isFavorite = newValue
        isTogglingFavorite = true

        Task {
            defer { isTogglingFavorite = false }
            do {
                try await ItemActions.setFavorite(
                    newValue,
                    itemID: id,
                    client: client,
                    userID: userID
                )
                await appState?.mirror.markLocalUserData(itemID: id, isFavorite: newValue)
                appState?.notifyFavoriteChanged()
            } catch {
                isFavorite = !newValue
            }
        }
    }
}
