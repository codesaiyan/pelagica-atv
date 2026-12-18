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

    /// Episode to bring into view, when the page opens from that episode's card.
    private let focusEpisode: BaseItemDto?

    /// Episode the row scrolls to and rings: the one the page opened from, then the one that just played.
    @Published private(set) var rowFocusEpisodeID: String?

    /// Episode that takes live focus once the row has drawn it, on page open or after the player closes.
    @Published private(set) var pendingFocusEpisodeID: String?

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

    init(item: BaseItemDto, focusEpisode: BaseItemDto? = nil) {
        self.item = item
        self.focusEpisode = focusEpisode
        rowFocusEpisodeID = focusEpisode?.id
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
            // Open on the episode the viewer came from, else the one to watch now.
            if focusEpisode == nil {
                rowFocusEpisodeID = nextEpisode?.id
            }
            pendingFocusEpisodeID = rowFocusEpisodeID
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
            // Bring the episode that just played back under the remote.
            if let rowFocusEpisodeID, episodes.contains(where: { $0.id == rowFocusEpisodeID }) {
                pendingFocusEpisodeID = rowFocusEpisodeID
            }
        }
        if item.type == .boxSet {
            await loadBoxSetItems()
        }
    }

    /// The row has written the focus, so the pending value is done.
    func clearPendingFocusEpisode() {
        pendingFocusEpisodeID = nil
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

    /// The item the Play button starts.
    private var playTarget: BaseItemDto? {
        switch item.type {
        case .series: nextEpisode
        case .boxSet: nextBoxSetItem
        default: item
        }
    }

    /// 0…1 progress into the item the Play button starts, drawn as the filled part of the pill.
    /// Nil when the target is fresh, watched, or has no run time to measure against.
    var playProgress: Double? {
        guard let target = playTarget,
              let watched = target.userData?.playbackPositionTicks, watched > 0,
              target.userData?.isPlayed != true,
              let runtime = target.runTimeTicks, runtime > 0 else { return nil }
        return min(1, Double(watched) / Double(runtime))
    }

    /// Episode the Play button acts on, so its card can carry the progress ring. Nil on other pages.
    var playTargetEpisodeID: String? {
        guard item.type == .series else { return nil }
        return playTarget?.id
    }

    /// Time left in the item the Play button starts, e.g. "23m left", next to the label. Nil when
    /// there is no progress or no run time.
    var playSubtitle: String? {
        guard playProgress != nil,
              let target = playTarget,
              let runtime = target.runTimeTicks,
              let watched = target.userData?.playbackPositionTicks else { return nil }
        let minutes = max(runtime - watched, 0) / 10_000_000 / 60
        let hours = minutes / 60
        let text = hours > 0 ? (minutes % 60 == 0 ? "\(hours)h" : "\(hours)h \(minutes % 60)m") : "\(minutes)m"
        return Strings.Home.timeRemaining(text)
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
        guard let target = playTarget else { return }
        startPlayback(for: target)
    }

    func startPlayback(for target: BaseItemDto) {
        guard target.id != nil else { return }
        // The row follows playback: it scrolls to the episode that just played, and to its
        // season when the player rolled into a new one.
        if item.type == .series, target.type == .episode {
            rowFocusEpisodeID = target.id
            if let seasonID = target.seasonID, seasonID != selectedSeasonID, seasons.contains(where: { $0.id == seasonID }) {
                selectedSeasonID = seasonID
            }
        }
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
            var parameters = Paths.GetItemsParameters(
                userID: userID,
                fields: [.mediaSources],
                ids: [id]
            )
            parameters.enableImages = false
            parameters.enableUserData = false
            parameters.enableTotalRecordCount = false
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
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
                await appState?.mirror.markLocalUserData(itemID: id, isFavorite: newValue)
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
                await appState?.mirror.markLocalUserData(itemID: id, isPlayed: markPlayed)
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
                await appState?.mirror.markLocalUserData(itemID: id, isPlayed: markPlayed)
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
        // The mirror row draws at once; the request below replaces it.
        var appliedLocal = false
        if let local = await appState?.mirror.item(id: id) {
            item = local
            isFavorite = local.userData?.isFavorite ?? false
            appliedLocal = true
        }
        // Else the full item from the last visit draws at once; the request below replaces it.
        if !appliedLocal, let identity = shelfIdentity,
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
        guard let seriesID = item.id else { return }
        if let local = await appState?.mirror.nextEpisode(seriesID: seriesID) {
            nextEpisode = local
            return
        }
        guard let client else { return }
        do {
            nextEpisode = try await ItemActions.nextEpisode(seriesID: seriesID, client: client, userID: userID)
        } catch {
            // The Play button just falls back to a generic label.
        }
    }

    private func loadSeasons() async {
        guard let seriesID = item.id else { return }
        if let local = await appState?.mirror.seasons(seriesID: seriesID) {
            applySeasons(local)
            return
        }
        guard let client else { return }
        do {
            let result = try await client.send(Paths.getSeasons(seriesID: seriesID, parameters: .init(
                userID: userID,
                enableImages: false,
                enableUserData: false
            ))).value
            applySeasons(result.items ?? [])
        } catch {
            // The episodes section just won't show if seasons fail to load.
        }
    }

    private func applySeasons(_ loaded: [BaseItemDto]) {
        seasons = loaded
        // The episode the user came from decides the season.
        let focusSeasonID = focusEpisode?.seasonID
        let targetNumber = focusEpisode?.parentIndexNumber ?? nextEpisode?.parentIndexNumber
        selectedSeasonID =
            focusSeasonID.flatMap { id in seasons.first(where: { $0.id == id }) }?.id
            ?? seasons.first(where: { $0.indexNumber == targetNumber })?.id
            ?? seasons.first?.id
    }

    func loadEpisodes(seasonID: String) async {
        guard let seriesID = item.id else { return }
        if let local = await appState?.mirror.episodes(seriesID: seriesID, seasonID: seasonID) {
            episodes = local
            return
        }
        guard let client else { return }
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
        guard let boxSetID = item.id, !isLoadingMoreBoxSetItems else { return }
        isLoadingMoreBoxSetItems = true
        defer { isLoadingMoreBoxSetItems = false }
        if let page = await appState?.mirror.boxSetItems(
            boxSetID: boxSetID,
            offset: boxSetItems.count,
            limit: Self.boxSetPageSize
        ) {
            boxSetItems.append(contentsOf: page.items)
            lastBoxSetPageWasFull = page.hasMore
            boxSetTotalCount = boxSetItems.count
            return
        }
        guard let client else { return }
        do {
            var parameters = Paths.GetItemsParameters(
                userID: userID,
                startIndex: boxSetItems.count,
                limit: Self.boxSetPageSize,
                parentID: boxSetID,
                enableUserData: true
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

    func loadMoreBoxSetItemsIfNeeded(at index: Int) {
        guard hasMoreBoxSetItems, !isLoadingMoreBoxSetItems,
              boxSetItems.indices.contains(index) else { return }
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
                var parameters = Paths.GetItemsParameters(
                    locationTypes: [LocationType.fileSystem],
                    limit: 20,
                    parentID: coll.id,
                    enableUserData: false,
                    imageTypeLimit: 1,
                    enableImageTypes: [.primary]
                )
                parameters.enableTotalRecordCount = false
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                guard let items = result.items else { continue }
                if items.isEmpty { continue }
                collectionItems[collName] = items
            }
        } catch {

        }
    }
}
