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
    @Published private(set) var isLoading = false
    @Published private(set) var isUpdatingFavorite = false
    @Published var favoriteActionErrorMessage: String?
    @Published var watchActionErrorMessage: String?
    @Published private(set) var similarItems: [BaseItemDto] = []
    @Published private(set) var isLoadingRelatedHubs = false
    @Published private(set) var relatedHubsErrorMessage: String?
    @Published private(set) var extras: [BaseItemDto] = []
    @Published private(set) var cast: [DetailCastMember] = []

    @Published private(set) var seasons: [BaseItemDto] = []
    @Published var selectedSeasonID: String?
    @Published private(set) var episodes: [BaseItemDto] = []
    @Published private(set) var isLoadingSeasons = false
    @Published private(set) var isLoadingEpisodes = false
    @Published private(set) var seasonsErrorMessage: String?
    @Published private(set) var episodesErrorMessage: String?

    /// Episode to bring into view, when the page opens from that episode's card.
    private let focusEpisode: BaseItemDto?
    /// Episode the row scrolls to and rings: the one the page opened from, then the one that just played.
    @Published private(set) var rowFocusEpisodeID: String?

    // Box sets.
    @Published private(set) var boxSetItems: [BaseItemDto] = []
    @Published private(set) var isLoadingMoreBoxSetItems = false
    private var lastBoxSetPageWasFull = false
    private static let boxSetPageSize = 48

    // Tracks and versions.
    @Published private(set) var versions: [MediaSourceInfo] = []
    @Published private(set) var selectedVersionID: String?
    @Published private(set) var automaticVersionID: String?
    @Published private(set) var hasVersionPreference = false
    @Published private(set) var audioTracks: [DetailTrack] = []
    @Published private(set) var subtitleTracks: [DetailTrack] = []
    @Published private(set) var selectedAudioStreamIndex: Int?
    @Published private(set) var selectedSubtitleStreamIndex: Int?
    @Published private(set) var isLoadingTracks = false
    @Published private(set) var trackItemID: String?
    private var requestedTrackItemID: String?
    private var trackMediaItem: BaseItemDto?
    private var tracksLoaded = false

    // Watched and favorite writes.
    private var updatingPlayedIDs: Set<String> = []
    private var updatingFavoriteIDs: Set<String> = []
    private var favoriteOverrides: [String: Bool] = [:]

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
        isLoading = true
        await loadFullItem()
        updateCast()
        isLoading = false

        if item.type == .boxSet {
            await loadBoxSetItems()
            return
        }

        isLoadingRelatedHubs = true
        async let related: Void = loadSimilarItems()
        async let trailers: Void = loadExtras()

        if item.type == .series {
            await loadNextEpisode()
            rowFocusEpisodeID = focusEpisode?.id ?? nextEpisode?.id
            await loadSeasons(preserveSelection: false)
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
            if let target = nextEpisode ?? episodes.first {
                await loadTracks(for: target)
            }
        } else if item.type == .season {
            let seasonID = item.id
            await loadTracks(for: item)
            if let seasonID {
                await loadEpisodes(seasonID: seasonID)
            }
        } else {
            await loadTracks(for: item)
        }

        _ = await (related, trailers)
    }

    /// Refreshes progress after the player closes.
    func playbackEnded() async {
        await refreshUserData()
        if item.type == .series {
            await loadNextEpisode()
            await loadSeasons(preserveSelection: true)
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
            if let target = nextEpisode ?? episodes.first {
                await loadTracks(for: target, force: true)
            }
        } else if item.type == .season {
            if let seasonID = item.id {
                await loadEpisodes(seasonID: seasonID)
            }
            await loadTracks(for: item, force: true)
        } else {
            await loadTracks(for: item, force: true)
        }
        if item.type == .boxSet {
            await loadBoxSetItems()
        }
    }

    // MARK: - Derived hero and action state

    var playLabel: String {
        let title = playActionTitle
        guard [.series, .season].contains(item.type), let episode = playTarget?.detailEpisodeLabel else {
            return title
        }
        return "\(title) \(episode)"
    }

    var playActionTitle: String {
        guard let target = playTarget else { return DetailStrings.play }
        return target.detailHasProgress ? DetailStrings.resume : DetailStrings.play
    }

    /// The item the Play button starts.
    private var playTarget: BaseItemDto? {
        switch item.type {
        case .series:
            return nextEpisode ?? episodes.first
        case .season:
            return episodes.first(where: { !$0.detailIsPlayed }) ?? episodes.first ?? item
        case .boxSet:
            return nextBoxSetItem
        default:
            return item
        }
    }

    /// 0…1 progress into the item the Play button starts.
    var playProgress: Double? {
        playTarget?.detailProgress
    }

    /// Time left on the item the play button resumes, e.g. "23 min".
    var playSubtitle: String? {
        playTarget?.detailShortRemainingTimeText
    }

    var showsPlayFromStartButton: Bool {
        playTarget?.detailHasProgress == true
    }

    var isPlayed: Bool {
        item.detailIsPlayed
    }

    var hasProgress: Bool {
        item.detailHasProgress
    }

    var shouldShowBothWatchActions: Bool {
        hasProgress
    }

    var watchActionIcon: String {
        isPlayed ? "checkmark.circle.fill" : "checkmark.circle"
    }

    var watchActionTitle: String {
        isPlayed ? DetailStrings.markUnwatched : DetailStrings.markWatched
    }

    var shouldShowFavoriteButton: Bool {
        item.detailCanFavorite
    }

    var favoriteActionIcon: String {
        isFavorite ? "heart.fill" : "heart"
    }

    var favoriteActionTitle: String {
        isFavorite ? DetailStrings.removeFavorite : DetailStrings.addFavorite
    }

    func isFavorite(for target: BaseItemDto) -> Bool {
        guard let id = target.id else { return false }
        if id == item.id { return isFavorite }
        if let override = favoriteOverrides[id] {
            return override
        }
        return target.userData?.isFavorite ?? false
    }

    func isUpdatingPlayed(itemID: String?) -> Bool {
        guard let itemID else { return false }
        return updatingPlayedIDs.contains(itemID)
    }

    func isUpdatingFavorite(itemID: String?) -> Bool {
        guard let itemID else { return false }
        return updatingFavoriteIDs.contains(itemID)
    }

    var isUpdatingWatchStatus: Bool {
        isUpdatingPlayed(itemID: item.id)
    }

    // MARK: - Playback

    func play() {
        guard let target = playTarget else { return }
        startPlayback(for: target)
    }

    func playFromStart() {
        guard let target = playTarget else { return }
        startPlayback(for: target, fromStart: true)
    }

    func startPlayback(for target: BaseItemDto, fromStart: Bool = false) {
        guard let targetID = target.id else { return }
        // The row follows playback: it scrolls to the episode that just played, and to its
        // season when the player rolled into a new one.
        if item.type == .series, target.type == .episode {
            rowFocusEpisodeID = targetID
            if let seasonID = target.seasonID, seasonID != selectedSeasonID,
               seasons.contains(where: { $0.id == seasonID }) {
                selectedSeasonID = seasonID
            }
        }

        let startTicks = fromStart ? 0 : (target.userData?.playbackPositionTicks ?? 0)
        var mediaSourceID: String?
        var audioStreamIndex: Int?
        var subtitleOverride: PlaybackSubtitleOverride?

        if trackItemID == targetID, tracksLoaded, let source = selectedVersion {
            mediaSourceID = source.id ?? selectedVersionID
            audioStreamIndex = selectedAudioStreamIndex
            subtitleOverride = selectedSubtitleStreamIndex.map { .stream($0) } ?? .off
        }

        playbackTarget = PlaybackTarget(
            item: target,
            startTicks: startTicks,
            mediaSourceID: mediaSourceID,
            audioStreamIndex: audioStreamIndex,
            subtitleOverride: subtitleOverride
        )
    }

    // MARK: - Watched and favorite actions

    func toggleWatchStatus() {
        Task { await setPlayed(item, played: shouldShowBothWatchActions ? true : !isPlayed) }
    }

    func markWatched() {
        Task { await setPlayed(item, played: true) }
    }

    func markUnwatched() {
        Task { await setPlayed(item, played: false) }
    }

    func setPlayed(_ target: BaseItemDto, played: Bool) async {
        guard let client, let id = target.id, !updatingPlayedIDs.contains(id) else { return }
        updatingPlayedIDs.insert(id)
        watchActionErrorMessage = nil
        defer { updatingPlayedIDs.remove(id) }

        do {
            let userData = try await ItemActions.setPlayed(played, itemID: id, client: client, userID: userID)
            await appState?.mirror.markLocalUserData(itemID: id, isPlayed: played)
            appState?.notifyWatchStateChanged()

            if id == item.id {
                item.userData = userData
                if item.type == .series || item.type == .season {
                    await reloadEpisodesAfterWatchChange()
                }
            } else {
                if let index = episodes.firstIndex(where: { $0.id == id }) {
                    episodes[index].userData = userData
                }
                if nextEpisode?.id == id {
                    nextEpisode = nil
                }
                if item.type == .series {
                    await loadNextEpisode()
                    await loadSeasons(preserveSelection: true)
                }
            }
        } catch {
            watchActionErrorMessage = "Couldn’t update the watch status."
        }
    }

    func togglePlayed(_ episode: BaseItemDto) {
        Task { await setPlayed(episode, played: !episode.detailIsPlayed) }
    }

    private func reloadEpisodesAfterWatchChange() async {
        if item.type == .series {
            await loadNextEpisode()
            await loadSeasons(preserveSelection: true)
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
            if let target = nextEpisode ?? episodes.first {
                await loadTracks(for: target, force: true)
            }
        } else if let seasonID = item.id {
            await loadEpisodes(seasonID: seasonID)
        }
    }

    func toggleFavorite() {
        Task { await toggleFavorite(for: item) }
    }

    func toggleFavorite(for target: BaseItemDto) async {
        guard let client, let id = target.id, !updatingFavoriteIDs.contains(id) else { return }
        updatingFavoriteIDs.insert(id)
        favoriteActionErrorMessage = nil
        defer { updatingFavoriteIDs.remove(id) }

        let newValue = !isFavorite(for: target)
        do {
            try await ItemActions.setFavorite(newValue, itemID: id, client: client, userID: userID)
            favoriteOverrides[id] = newValue
            if id == item.id {
                isFavorite = newValue
                item.userData?.isFavorite = newValue
            } else if let index = episodes.firstIndex(where: { $0.id == id }) {
                episodes[index].userData?.isFavorite = newValue
            }
            await appState?.mirror.markLocalUserData(itemID: id, isFavorite: newValue)
            appState?.notifyWatchStateChanged()
        } catch {
            favoriteActionErrorMessage = "Couldn’t save the favorite."
        }
    }

    // MARK: - Version and track selection

    var selectedVersion: MediaSourceInfo? {
        guard let selectedVersionID else { return nil }
        return versions.first { $0.id?.caseInsensitiveCompare(selectedVersionID) == .orderedSame }
    }

    var automaticVersion: MediaSourceInfo? {
        guard let automaticVersionID else { return nil }
        return versions.first { $0.id?.caseInsensitiveCompare(automaticVersionID) == .orderedSame }
    }

    var versionLabels: [String] {
        DetailVersionLabels.labels(for: versions)
    }

    var versionTitle: String {
        guard let selectedVersion else { return DetailStrings.version }
        let badges = selectedVersion.detailBadgeLabels
        return badges.isEmpty ? selectedVersion.detailShortLabel : badges.joined(separator: " · ")
    }

    var selectedAudioTrackTitle: String? {
        if let selected = audioTracks.first(where: { $0.id == selectedAudioStreamIndex }) {
            return selected.displayTitle
        }
        return audioTracks.first?.displayTitle
    }

    var selectedSubtitleTrackTitle: String {
        subtitleTracks.first(where: { $0.id == selectedSubtitleStreamIndex })?.displayTitle ?? DetailStrings.off
    }

    func heroBadges(for media: BaseItemDto) -> [String] {
        if trackItemID == media.id, let selectedVersion {
            return selectedVersion.detailBadgeLabels
        }
        if let resolution = media.mediaSources?.first?.detailResolutionLabel {
            return [resolution]
        }
        return []
    }

    func loadTracks(for media: BaseItemDto, force: Bool = false) async {
        guard let id = media.id else { return }
        if !force, trackItemID == id, tracksLoaded {
            return
        }
        requestedTrackItemID = id
        isLoadingTracks = true
        defer {
            if requestedTrackItemID == id {
                isLoadingTracks = false
            }
        }

        do {
            let full: BaseItemDto
            if let sources = media.mediaSources, !sources.isEmpty {
                full = media
            } else {
                guard let client else { return }
                full = try await client.send(Paths.getItem(itemID: id, userID: userID)).value
            }
            guard requestedTrackItemID == id, !Task.isCancelled else { return }
            applyTracks(from: full)
        } catch {
            guard requestedTrackItemID == id else { return }
            // Leave the pickers hidden when the streams cannot be read.
            trackItemID = id
            trackMediaItem = media
            tracksLoaded = false
            versions = media.mediaSources ?? []
            automaticVersionID = defaultVersion(in: versions)?.id
            selectedVersionID = automaticVersionID
            hasVersionPreference = false
            audioTracks = []
            subtitleTracks = []
            selectedAudioStreamIndex = nil
            selectedSubtitleStreamIndex = nil
        }
    }

    private func applyTracks(from full: BaseItemDto) {
        trackItemID = full.id
        trackMediaItem = full
        tracksLoaded = true
        versions = full.mediaSources ?? []
        automaticVersionID = defaultVersion(in: versions)?.id
        selectedVersionID = automaticVersionID
        hasVersionPreference = false
        if let source = selectedVersion ?? versions.first {
            applyStreamDefaults(for: source, item: full)
        } else {
            audioTracks = []
            subtitleTracks = []
            selectedAudioStreamIndex = nil
            selectedSubtitleStreamIndex = nil
        }
    }

    private func defaultVersion(in sources: [MediaSourceInfo]) -> MediaSourceInfo? {
        sources.first(where: { $0.isSupportsDirectPlay == true }) ?? sources.first
    }

    private func applyStreamDefaults(for source: MediaSourceInfo, item: BaseItemDto, applyRemembered: Bool = true) {
        let streams = source.mediaStreams ?? []
        let audioStreams = streams.filter { $0.type == .audio }
        let subtitleStreams = streams.filter { $0.type == .subtitle }
        audioTracks = audioStreams.compactMap(DetailTrack.init(stream:))
        subtitleTracks = subtitleStreams.compactMap(DetailTrack.init(stream:))

        let validAudio = Set(audioTracks.map(\.id))
        let validSubtitles = Set(subtitleTracks.map(\.id))
        let serverAudio = source.defaultAudioStreamIndex.flatMap { validAudio.contains($0) ? $0 : nil }
            ?? audioTracks.first(where: \.isDefault)?.id
            ?? audioTracks.first?.id
        let serverSubtitle = source.defaultSubtitleStreamIndex.flatMap { validSubtitles.contains($0) ? $0 : nil }

        selectedAudioStreamIndex = serverAudio
        selectedSubtitleStreamIndex = serverSubtitle

        guard applyRemembered,
              let prefs = TrackPreferences(userID: userID)
        else { return }
        let remembered = prefs.resolve(for: item, audioStreams: audioStreams, subtitleStreams: subtitleStreams)

        if let audioIndex = remembered.audioIndex, validAudio.contains(audioIndex) {
            selectedAudioStreamIndex = audioIndex
        }
        switch remembered.subtitle {
        case .off:
            selectedSubtitleStreamIndex = nil
        case let .stream(index):
            if validSubtitles.contains(index) {
                selectedSubtitleStreamIndex = index
            }
        case nil:
            break
        }
    }

    func selectVersion(id: String?) async {
        let targetID = id ?? automaticVersionID
        guard let source = versions.first(where: { $0.id?.caseInsensitiveCompare(targetID ?? "") == .orderedSame }) else {
            return
        }
        let wasPreference = hasVersionPreference
        hasVersionPreference = id != nil
        guard source.id != selectedVersionID || wasPreference != hasVersionPreference else { return }
        selectedVersionID = source.id
        if let full = trackMediaItem {
            applyStreamDefaults(for: source, item: full)
        }
    }

    func selectAudioTrack(_ track: DetailTrack) {
        guard selectedAudioStreamIndex != track.id else { return }
        selectedAudioStreamIndex = track.id
        if let item = trackMediaItem,
           let stream = item.mediaSources?.flatMap { $0.mediaStreams ?? [] }.first(where: { $0.index == track.id }) {
            TrackPreferences(userID: userID)?.rememberAudio(stream, for: item)
        }
    }

    func selectSubtitleTrack(_ track: DetailTrack?) {
        guard selectedSubtitleStreamIndex != track?.id else { return }
        selectedSubtitleStreamIndex = track?.id
        guard let item = trackMediaItem else { return }
        let stream = track.flatMap { track in
            item.mediaSources?.flatMap { $0.mediaStreams ?? [] }.first(where: { $0.index == track.id })
        }
        TrackPreferences(userID: userID)?.rememberSubtitle(stream, for: item)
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

    private func updateCast() {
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

    private func loadNextEpisode() async {
        guard let seriesID = item.id else { return }
        guard item.type == .series else { return }
        if let local = await appState?.mirror.nextEpisode(seriesID: seriesID) {
            nextEpisode = local
            return
        }
        guard let client else { return }
        do {
            nextEpisode = try await ItemActions.nextEpisode(seriesID: seriesID, fields: [.overview, .genres], client: client, userID: userID)
        } catch {
            // The Play button just falls back to a generic label.
        }
    }

    private func loadSeasons(preserveSelection: Bool) async {
        guard item.type == .series, let seriesID = item.id else { return }
        isLoadingSeasons = true
        seasonsErrorMessage = nil
        defer { isLoadingSeasons = false }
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
            if let local = await appState?.mirror.seasons(seriesID: seriesID), !local.isEmpty {
                applySeasons(local, preserveSelection: preserveSelection)
            } else {
                seasons = []
                selectedSeasonID = nil
                seasonsErrorMessage = error.localizedDescription
            }
        }
    }

    private func applySeasons(_ loaded: [BaseItemDto], preserveSelection: Bool) {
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
            episodes = result.items ?? []
        } catch {
            if selectedSeasonID == seasonID, let local = await appState?.mirror.episodes(seriesID: seriesID, seasonID: seasonID), !local.isEmpty {
                episodes = local
            } else if selectedSeasonID == seasonID || item.type == .season {
                episodes = []
                episodesErrorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Extras and related

    private func loadExtras() async {
        guard let client, let itemID = item.id else { return }
        let trailers = (try? await client.send(Paths.getLocalTrailers(itemID: itemID, userID: userID)).value) ?? []
        let features = (try? await client.send(Paths.getSpecialFeatures(itemID: itemID, userID: userID)).value) ?? []
        var seen = Set<String>()
        extras = (trailers + features).filter { extra in
            guard let id = extra.id, seen.insert(id).inserted else { return false }
            let isClip = extra.detailIsClip || extra.type == .movie || extra.type == .episode
            return isClip && extra.mediaSources?.isEmpty != true
        }
    }

    private func loadSimilarItems() async {
        defer { isLoadingRelatedHubs = false }
        relatedHubsErrorMessage = nil
        guard let client, let itemID = item.id else {
            similarItems = []
            return
        }
        do {
            let result = try await client.send(Paths.getSimilarItems(
                itemID: itemID,
                parameters: .init(userID: userID, limit: 20)
            )).value
            similarItems = result.items ?? []
        } catch {
            similarItems = []
            relatedHubsErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Box sets

    private var nextBoxSetItem: BaseItemDto? {
        let playable = CollectionSorting.sort(boxSetItems, by: .premiereDateAsc).filter { $0.isFolder != true }
        let inProgress = playable.first {
            ($0.userData?.playbackPositionTicks ?? 0) > 0 && $0.userData?.isPlayed != true
        }
        return inProgress
            ?? playable.first { $0.userData?.isPlayed != true }
            ?? playable.first
    }

    private var hasMoreBoxSetItems: Bool {
        lastBoxSetPageWasFull
    }

    private func loadBoxSetItems() async {
        boxSetItems = []
        await loadBoxSetPage()
    }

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
            parameters.imageTypeLimit = 1
            parameters.enableImageTypes = [.primary]
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            let page = result.items ?? []
            boxSetItems.append(contentsOf: page)
            lastBoxSetPageWasFull = page.count >= Self.boxSetPageSize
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
}
