//
//  ItemDetailModel+Data.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI

extension ItemDetailModel {

    // MARK: - Data loading

    /// Only the user's data changed, so ask for that small object, not the whole item.
    func refreshUserData() async {
        guard let client, let id = item.id, let userID else { return }
        let request = Paths.userItemData(itemID: id, userID: userID)
        guard let userData = try? await client.send(request).value else { return }
        item.userData = userData
        isFavorite = userData.isFavorite ?? isFavorite
    }

    func loadFullItem() async {
        guard let id = item.id else { return }
        var appliedLocal = false
        if let local = await appState?.mirror.item(id: id) {
            item = local
            isFavorite = local.userData?.isFavorite ?? false
            appliedLocal = true
            if local.people != nil { return }
        }
        // The stub from the grid draws at once; the request below replaces it.
        if !appliedLocal, let identity = shelfIdentity,
           let cached = await ShelfCache.loadJSONAsync(
               BaseItemDto.self,
               key: "item-\(id)",
               server: identity.server,
               user: identity.user
           ) {
            item = cached
            isFavorite = cached.userData?.isFavorite ?? false
        }
        guard let client, let userID else { return }
        do {
            let full = try await client.send(Paths.userItem(itemID: id, userID: userID)).value
            item = full
            isFavorite = full.userData?.isFavorite ?? false
            if let identity = shelfIdentity, !appliedLocal {
                ShelfCache.saveJSON(full, key: "item-\(id)", server: identity.server, user: identity.user)
            }
            await appState?.mirror.enrichItem(full)
        } catch {
            // The stub data passed in from the grid is enough to render the page.
        }
    }

    func updateCast() {
        cast = (item.people ?? []).map { person in
            DetailCastMember(
                id: person.id ?? "\(person.name ?? "")-\(person.role ?? "")",
                personID: person.id,
                name: person.name ?? "",
                character: person.role,
                imageURL: DetailArtwork.castURL(person: person, client: client)
            )
        }
    }

    func loadNextEpisode() async {
        guard let seriesID = item.id else { return }
        guard item.type == .series else { return }
        if let local = await appState?.mirror.nextEpisode(seriesID: seriesID) {
            nextEpisode = local
            return
        }
        guard let client else { return }
        do {
            nextEpisode = try await ItemActions.nextEpisode(
                seriesID: seriesID,
                fields: [.overview, .genres],
                client: client,
                userID: userID
            )
        } catch {
            // The Play button just falls back to a generic label.
        }
    }

    func loadSeasons(preserveSelection: Bool) async {
        guard item.type == .series, let seriesID = item.id else { return }
        isLoadingSeasons = true
        seasonsErrorMessage = nil
        defer { isLoadingSeasons = false }
        if let local = await appState?.mirror.seasons(seriesID: seriesID), !local.isEmpty {
            applySeasons(local, preserveSelection: preserveSelection)
            return
        }
        do {
            guard let client else { throw URLError(.notConnectedToInternet) }
            let result = try await client.send(Paths.getSeasons(seriesID: seriesID, parameters: .init(
                userID: userID,
                fields: [.overview, .genres],
                enableImages: true,
                imageTypeLimit: 1,
                enableImageTypes: [.primary],
                enableUserData: true
            ))).value
            applySeasons(result.items ?? [], preserveSelection: preserveSelection)
        } catch {
            seasons = []
            selectedSeasonID = nil
            seasonsErrorMessage = error.localizedDescription
        }
    }

    func applySeasons(_ loaded: [BaseItemDto], preserveSelection: Bool) {
        seasons = loaded
        if preserveSelection,
           let currentID = selectedSeasonID,
           loaded.contains(where: { $0.id == currentID }) {
            selectedSeasonID = currentID
            return
        }
        if let focusSeasonID = focusEpisode?.seasonID,
           let match = loaded.first(where: { $0.id == focusSeasonID }) {
            selectedSeasonID = match.id
            return
        }
        let targetNumber = focusEpisode?.parentIndexNumber ?? nextEpisode?.parentIndexNumber
        if let targetNumber,
           let match = loaded.first(where: { $0.indexNumber == targetNumber }) {
            selectedSeasonID = match.id
            return
        }
        if let regular = loaded.first(where: { ($0.indexNumber ?? 0) > 0 }) {
            selectedSeasonID = regular.id
            return
        }
        selectedSeasonID = loaded.first?.id
    }

    func selectSeason(id: String) async {
        guard id != selectedSeasonID else { return }
        selectedSeasonID = id
        episodes = []
        episodesErrorMessage = nil
        await loadEpisodes(seasonID: id)
    }

    func loadEpisodes(seasonID: String) async {
        let seriesID = item.type == .series ? item.id : (item.seriesID ?? item.id)
        guard let seriesID else { return }
        isLoadingEpisodes = true
        episodesErrorMessage = nil
        defer { isLoadingEpisodes = false }
        if let local = await appState?.mirror.episodes(seriesID: seriesID, seasonID: seasonID),
           !local.isEmpty {
            guard selectedSeasonID == seasonID || item.type == .season else { return }
            episodes = IdentifiedArray(validItems: local)
            return
        }
        do {
            guard let client else { throw URLError(.notConnectedToInternet) }
            let result = try await client.send(Paths.getEpisodes(seriesID: seriesID, parameters: .init(
                userID: userID,
                fields: [.overview, .genres],
                seasonID: seasonID,
                enableImages: true,
                imageTypeLimit: 1,
                enableImageTypes: [.primary],
                enableUserData: true
            ))).value
            guard selectedSeasonID == seasonID || item.type == .season else { return }
            episodes = IdentifiedArray(validItems: result.items ?? [])
        } catch {
            guard selectedSeasonID == seasonID || item.type == .season else { return }
            episodes = []
            episodesErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Related

    func loadSimilarItems() async {
        defer { isLoadingRelatedHubs = false }
        relatedHubsErrorMessage = nil
        guard let client, let itemID = item.id else {
            similarItems = []
            return
        }
        let key = "similar-\(itemID)"
        if let identity = shelfIdentity,
           let cached = await ShelfCache.loadJSONAsync(
               [BaseItemDto].self,
               key: key,
               server: identity.server,
               user: identity.user,
               maxAge: Self.similarCacheSeconds
           ) {
            similarItems = IdentifiedArray(validItems: cached)
            return
        }
        do {
            let result = try await client.send(Paths.getSimilarItems(
                itemID: itemID,
                parameters: .init(userID: userID, limit: 20)
            )).value
            let items = result.items ?? []
            similarItems = IdentifiedArray(validItems: items)
            if let identity = shelfIdentity {
                ShelfCache.saveJSON(items, key: key, server: identity.server, user: identity.user)
            }
        } catch {
            if let identity = shelfIdentity,
               let stale = await ShelfCache.loadJSONAsync(
                   [BaseItemDto].self,
                   key: key,
                   server: identity.server,
                   user: identity.user
               ) {
                similarItems = IdentifiedArray(validItems: stale)
            } else {
                similarItems = []
                relatedHubsErrorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Box sets

    var nextBoxSetItem: BaseItemDto? {
        let playable = boxSetPlayable ?? DetailPlaybackPolicy.playableBoxSetItems(from: boxSetItems)
        return DetailPlaybackPolicy.nextBoxSetItem(fromPlayable: playable)
    }

    var hasMoreBoxSetItems: Bool {
        lastBoxSetPageWasFull
    }

    func loadBoxSetItems() async {
        boxSetItems = []
        boxSetPlayable = []
        await loadBoxSetPage()
    }

    func loadBoxSetPage() async {
        guard let boxSetID = item.id, !isLoadingMoreBoxSetItems else { return }
        isLoadingMoreBoxSetItems = true
        defer { isLoadingMoreBoxSetItems = false }
        if let page = await appState?.mirror.boxSetItems(
            boxSetID: boxSetID,
            afterItemID: boxSetItems.last?.id,
            limit: Self.boxSetPageSize
        ) {
            appendBoxSetPage(page.items)
            lastBoxSetPageWasFull = page.hasMore
            return
        }
        guard let client, let userID else { return }
        do {
            var parameters = Paths.GetItemsParameters(
                userID: userID,
                startIndex: boxSetItems.count,
                limit: Self.boxSetPageSize,
                parentID: boxSetID,
                enableUserData: true
            )
            parameters.enableTotalRecordCount = false
            parameters.imageTypeLimit = 1
            parameters.enableImageTypes = [.primary]
            let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
            let page = result.items ?? []
            appendBoxSetPage(page)
            lastBoxSetPageWasFull = page.count >= Self.boxSetPageSize
        } catch {
            // The box set row just won't show if its items fail to load.
        }
    }

    private func appendBoxSetPage(_ page: [BaseItemDto]) {
        let existingIDs = Set(boxSetItems.compactMap(\.id))
        let added = page.filter { item in
            guard let id = item.id, !id.isEmpty else { return false }
            return !existingIDs.contains(id)
        }
        let playable = boxSetPlayable ?? DetailPlaybackPolicy.playableBoxSetItems(from: boxSetItems)
        boxSetItems.append(validItems: page)
        boxSetPlayable = DetailPlaybackPolicy.appendingBoxSetPage(playable: playable, page: added)
    }

    func loadMoreBoxSetItemsIfNeeded(at index: Int) {
        guard hasMoreBoxSetItems, !isLoadingMoreBoxSetItems,
              boxSetItems.indices.contains(index) else { return }
        guard index >= boxSetItems.count - 8 else { return }
        Task { await loadBoxSetPage() }
    }
}
