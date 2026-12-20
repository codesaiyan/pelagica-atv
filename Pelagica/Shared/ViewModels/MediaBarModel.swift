//
//  MediaBarModel.swift
//  Pelagica
//

import Combine
import Foundation
import JellyfinAPI

@MainActor
final class MediaBarModel: ObservableObject {
    @Published private(set) var isFavorite = false
    @Published private(set) var isTogglingFavorite = false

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
        guard let client = appState?.client, let id = item?.id, !isTogglingFavorite else { return }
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
                    userID: appState?.currentUser?.id
                )
                await appState?.mirror.markLocalUserData(itemID: id, isFavorite: newValue)
                appState?.notifyWatchStateChanged()
            } catch {
                isFavorite = !newValue
            }
        }
    }
}
