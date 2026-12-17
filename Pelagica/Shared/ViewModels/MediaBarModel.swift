//
//  MediaBarModel.swift
//  Pelagica
//

import Combine
import Foundation
import JellyfinAPI

@MainActor
final class MediaBarModel: ObservableObject {
    @Published private(set) var nextEpisode: BaseItemDto?
    @Published private(set) var isFavorite = false
    @Published private(set) var isTogglingFavorite = false

    private var item: BaseItemDto?
    private var appState: AppState?
    private var nextEpisodeBySeriesID: [String: BaseItemDto] = [:]
    private var seriesWithoutNextEpisode = Set<String>()
    private var cacheWatchStateVersion: Int?

    func bind(appState: AppState) {
        self.appState = appState
    }

    func show(_ item: BaseItemDto?) async {
        self.item = item
        isFavorite = item?.userData?.isFavorite ?? false
        await loadNextEpisode()
    }

    func toggleFavorite() {
        guard let client = appState?.client, let id = item?.id, !isTogglingFavorite else { return }
        let newValue = !isFavorite
        isFavorite = newValue
        isTogglingFavorite = true

        Task {
            defer { isTogglingFavorite = false }
            do {
                try await ItemActions.setFavorite(newValue, itemID: id, client: client, userID: appState?.currentUser?.id)
                appState?.notifyWatchStateChanged()
            } catch {
                isFavorite = !newValue
            }
        }
    }

    private func loadNextEpisode() async {
        nextEpisode = nil
        guard let client = appState?.client, item?.type == .series, let seriesID = item?.id else { return }
        let version = appState?.watchStateVersion
        if version != cacheWatchStateVersion {
            nextEpisodeBySeriesID.removeAll()
            seriesWithoutNextEpisode.removeAll()
            cacheWatchStateVersion = version
        }
        if let cached = nextEpisodeBySeriesID[seriesID] {
            nextEpisode = cached
            return
        }
        guard !seriesWithoutNextEpisode.contains(seriesID) else { return }
        do {
            let episode = try await ItemActions.nextEpisode(seriesID: seriesID, client: client, userID: appState?.currentUser?.id)
            guard item?.id == seriesID else { return }
            if let episode {
                nextEpisodeBySeriesID[seriesID] = episode
            } else {
                seriesWithoutNextEpisode.insert(seriesID)
            }
            nextEpisode = episode
        } catch {
            // The Play button just falls back to a generic label.
        }
    }
}
