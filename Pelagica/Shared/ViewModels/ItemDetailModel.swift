//
//  ItemDetailModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

@MainActor
final class ItemDetailModel: ObservableObject {
    @Published private(set) var item: BaseItemDto
    @Published private(set) var nextEpisode: BaseItemDto?
    @Published private(set) var isFavorite: Bool
    @Published private(set) var isTogglingFavorite = false
    @Published private(set) var isTogglingPlayed = false
    @Published private(set) var similarItems: [BaseItemDto] = []
    @Published private(set) var collectionItems: [String: [BaseItemDto]] = [:]

    @Published private(set) var seasons: [BaseItemDto] = []
    @Published var selectedSeasonID: String?
    @Published private(set) var episodes: [BaseItemDto] = []

    @Published private(set) var boxSetItems: [BaseItemDto] = []

    /// Versions of this item. Empty until the version button is pressed.
    @Published private(set) var versions: [MediaSourceInfo] = []
    @Published private(set) var isLoadingVersions = false
    @Published var selectedVersionID: String?
    private var boxSetTotalCount: Int?
    @Published private(set) var isLoadingMoreBoxSetItems = false
    private static let boxSetPageSize = 48

    @Published var playbackTarget: PlaybackTarget?

    private var appState: AppState?

    private var shelfIdentity: (server: String, user: String)? {
        guard let url = appState?.activeProfile?.serverURL, let user = appState?.currentUser?.id else { return nil }
        return (url.absoluteString, user)
    }

    init(item: BaseItemDto) {
        self.item = item
        isFavorite = item.userData?.isFavorite ?? false
    }

    func bind(appState: AppState) {
        self.appState = appState
    }

    private var client: JellyfinClient? { appState?.client }
    private var userID: String? { appState?.currentUser?.id }

    // MARK: - Lifecycle

    func load() async {
        await loadFullItem()
        if item.type == .boxSet {
            await loadBoxSetItems()
            return
        }
        await loadSimilarItems()
        if item.type == .series {
            await loadNextEpisode()
            await loadSeasons()
        }
        if item.type == .movie {
            await loadItemCollections()
        }
    }

    /// Refreshes progress after the player closes.
    func playbackEnded() async {
        await refreshUserData()
        if item.type == .series {
            await loadNextEpisode()
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
        }
        if item.type == .boxSet {
            await loadBoxSetItems()
        }
    }

    // MARK: - Derived state

    var playLabel: String {
        if item.type == .series {
            guard let nextEpisode else { return Strings.Item.play }
            let season = nextEpisode.parentIndexNumber ?? 1
            let episode = nextEpisode.indexNumber ?? 1
            return Strings.Item.playEpisode(season, episode)
        }

        let playable = item.type == .boxSet ? nextBoxSetItem : item
        guard let playable else { return Strings.Item.play }
        let hasProgress = (playable.userData?.playbackPositionTicks ?? 0) > 0 && playable.userData?.isPlayed != true
        return hasProgress ? Strings.Common.resume : Strings.Item.play
    }

    var isPlayed: Bool {
        item.userData?.isPlayed ?? false
    }

    private var isMovieOrSeries: Bool {
        item.type == .movie || item.type == .series
    }

    var showsFavoriteButton: Bool {
        isMovieOrSeries || item.type == .boxSet
    }

    var showsPlayedButton: Bool {
        isMovieOrSeries
    }

    var detailBadges: [DetailBadgeValue] {
        DetailBadges.defaultBadges.compactMap { DetailBadges.value(for: item, type: $0) }
    }

    /// A full page means there may be more. The server is not asked to count the set: that count
    /// runs over every title on each page, and the page shows no number.
    private var lastBoxSetPageWasFull = false

    var hasMoreBoxSetItems: Bool { lastBoxSetPageWasFull }

    var nextBoxSetItem: BaseItemDto? {
        let playable = CollectionSorting.sort(boxSetItems, by: .premiereDateAsc).filter { $0.isFolder != true }
        let inProgress = playable.first {
            ($0.userData?.playbackPositionTicks ?? 0) > 0 && $0.userData?.isPlayed != true
        }
        return inProgress
            ?? playable.first { $0.userData?.isPlayed != true }
            ?? playable.first
    }

    // MARK: - Actions

    func play() {
        let target: BaseItemDto? = switch item.type {
        case .series: nextEpisode
        case .boxSet: nextBoxSetItem
        default: item
        }
        guard let target else { return }
        startPlayback(for: target)
    }

    func startPlayback(for target: BaseItemDto) {
        guard target.id != nil else { return }
        let startTicks = target.userData?.playbackPositionTicks ?? 0
        let chosen = target.id == item.id ? selectedVersionID : nil

        guard chosen == nil, target.id == item.id else {
            playbackTarget = PlaybackTarget(item: target, startTicks: startTicks, mediaSourceID: chosen)
            return
        }

        // Play pressed without a pick: start the first version the server lists.
        Task {
            await loadVersionsIfNeeded()
            playbackTarget = PlaybackTarget(
                item: target,
                startTicks: startTicks,
                mediaSourceID: versions.first?.id
            )
        }
    }

    /// Fetches the item's versions once, on the first press of the version button.
    func loadVersionsIfNeeded() async {
        guard versions.isEmpty, !isLoadingVersions, let client, let id = item.id else { return }
        isLoadingVersions = true
        defer { isLoadingVersions = false }
        do {
            let result = try await client.send(Paths.getItems(parameters: .init(
                userID: userID,
                fields: [.mediaSources],
                ids: [id]
            ))).value
            versions = (result.items?.first?.mediaSources ?? []).filter { $0.id != nil }
            if versions.count < 2 { versions = [] }
        } catch {
            versions = []
        }
    }

    func toggleFavorite() {
        guard let client, let id = item.id, !isTogglingFavorite else { return }
        let newValue = !isFavorite
        isFavorite = newValue
        isTogglingFavorite = true

        Task {
            defer { isTogglingFavorite = false }
            do {
                try await ItemActions.setFavorite(newValue, itemID: id, client: client, userID: userID)
                item.userData?.isFavorite = newValue
                appState?.notifyWatchStateChanged()
            } catch {
                isFavorite = !newValue
            }
        }
    }

    func toggleItemPlayed() {
        guard let client, let id = item.id, !isTogglingPlayed else { return }
        let markPlayed = item.userData?.isPlayed != true
        isTogglingPlayed = true

        Task {
            defer { isTogglingPlayed = false }
            do {
                item.userData = try await ItemActions.setPlayed(markPlayed, itemID: id, client: client, userID: userID)
                appState?.notifyWatchStateChanged()
                if item.type == .series {
                    if let selectedSeasonID {
                        await loadEpisodes(seasonID: selectedSeasonID)
                    }
                    await loadNextEpisode()
                }
            } catch {
                // The button keeps the previous state.
            }
        }
    }

    func togglePlayed(_ episode: BaseItemDto) {
        guard let client, let id = episode.id else { return }
        let markPlayed = episode.userData?.isPlayed != true

        Task {
            do {
                let userData = try await ItemActions.setPlayed(markPlayed, itemID: id, client: client, userID: userID)
                if let index = episodes.firstIndex(where: { $0.id == id }) {
                    episodes[index].userData = userData
                }
                appState?.notifyWatchStateChanged()
                await refreshUserData()
                await loadNextEpisode()
            } catch {
                // The episode keeps its previous state, which the menu still reflects.
            }
        }
    }

    // MARK: - Data loading

    /// Only the user's data changed, so ask for that small object, not the whole item.
    private func refreshUserData() async {
        guard let client, let id = item.id else { return }
        guard let userData = try? await client.send(Paths.getItemUserData(itemID: id, userID: userID)).value else { return }
        item.userData = userData
        isFavorite = userData.isFavorite ?? isFavorite
    }

    private func loadFullItem() async {
        guard let client, let id = item.id else { return }
        // The full item from the last visit draws at once; the request below replaces it.
        if let identity = shelfIdentity,
           let cached = await ShelfCache.loadJSONAsync(BaseItemDto.self, key: "item-\(id)", server: identity.server, user: identity.user) {
            item = cached
            isFavorite = cached.userData?.isFavorite ?? false
        }
        do {
            let full = try await client.send(Paths.getItem(itemID: id, userID: userID)).value
            item = full
            isFavorite = full.userData?.isFavorite ?? false
            if let identity = shelfIdentity {
                ShelfCache.saveJSON(full, key: "item-\(id)", server: identity.server, user: identity.user)
            }
        } catch {
            // The stub data passed in from the grid is enough to render the page.
        }
    }

    private func loadNextEpisode() async {
        guard let client, let seriesID = item.id else { return }
        do {
            nextEpisode = try await ItemActions.nextEpisode(seriesID: seriesID, fields: [.overview], client: client, userID: userID)
        } catch {
            // The Play button just falls back to a generic label.
        }
    }

    private func loadSeasons() async {
        guard let client, let seriesID = item.id else { return }
        do {
            let result = try await client.send(Paths.getSeasons(seriesID: seriesID, parameters: .init(
                userID: userID
            ))).value
            seasons = result.items ?? []
            selectedSeasonID = seasons.first(where: { $0.indexNumber == nextEpisode?.parentIndexNumber })?.id ?? seasons.first?.id
        } catch {
            // The episodes section just won't show if seasons fail to load.
        }
    }

    func loadEpisodes(seasonID: String) async {
        guard let client, let seriesID = item.id else { return }
        do {
            // The episode cards draw the poster only.
            let result = try await client.send(Paths.getEpisodes(seriesID: seriesID, parameters: .init(
                userID: userID,
                fields: [.overview],
                seasonID: seasonID,
                enableImages: true,
                imageTypeLimit: 1,
                enableImageTypes: [.primary],
                enableUserData: true,
            ))).value
            episodes = result.items ?? []
        } catch {
            episodes = []
        }
    }

    private func loadBoxSetItems() async {
        boxSetItems = []
        boxSetTotalCount = nil
        await loadBoxSetPage()
    }

    /// Loads the next block of box set titles. 48 per request, same as the See All grid, keeps big sets light.
    private func loadBoxSetPage() async {
        guard let client, let boxSetID = item.id, !isLoadingMoreBoxSetItems else { return }
        isLoadingMoreBoxSetItems = true
        defer { isLoadingMoreBoxSetItems = false }
        do {
            var parameters = Paths.GetItemsParameters(
                userID: userID,
                startIndex: boxSetItems.count,
                limit: Self.boxSetPageSize,
                parentID: boxSetID,
                enableUserData: false
            )
            parameters.enableTotalRecordCount = false
            // The cards draw the poster only.
            parameters.imageTypeLimit = 1
            parameters.enableImageTypes = [.primary]
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            let page = result.items ?? []
            boxSetItems.append(contentsOf: page)
            lastBoxSetPageWasFull = page.count >= Self.boxSetPageSize
            boxSetTotalCount = result.totalRecordCount ?? boxSetItems.count
        } catch {
            // The box set row just won't show if its items fail to load.
        }
    }

    func loadMoreBoxSetItemsIfNeeded(current item: BaseItemDto) {
        guard hasMoreBoxSetItems, !isLoadingMoreBoxSetItems else { return }
        guard let index = boxSetItems.firstIndex(where: { $0.id == item.id }) else { return }
        guard index >= boxSetItems.count - 8 else { return }
        Task { await loadBoxSetPage() }
    }

    private func loadSimilarItems() async {
        guard let client, let itemID = item.id else { return }
        do {
            let result = try await client.send(Paths.getSimilarItems(itemID: itemID, parameters: .init(limit: 10))).value
            similarItems = result.items ?? []
        } catch {
            similarItems = []
        }
    }

    private func loadItemCollections() async {
        guard let client, let itemID = item.id else { return }
        do {
            let result = try await client.send(Paths.getItemCollections(itemID: itemID)).value
            guard let colls = result.items else { return }
            for coll in colls {
                guard let collName = coll.name else { continue }
                // A row, not the whole collection: big collections must not slow the page down.
                let result = try await client.send(Paths.getItems(parameters: .init(
                    locationTypes: [LocationType.fileSystem],
                    limit: 20,
                    parentID: coll.id,
                    enableUserData: false,
                    imageTypeLimit: 1,
                    enableImageTypes: [.primary]
                ))).value
                guard let items = result.items else { continue }
                if items.isEmpty { continue }
                collectionItems[collName] = items
            }
        } catch {

        }
    }
}
