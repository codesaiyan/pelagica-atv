//
//  ItemDetailModel.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

@MainActor
@Observable
final class ItemDetailModel {
    var item: BaseItemDto
    var nextEpisode: BaseItemDto?
    var isFavorite: Bool
    var isLoading = false
    var isUpdatingFavorite = false
    var favoriteActionErrorMessage: String?
    var watchActionErrorMessage: String?
    var similarItems: IdentifiedArrayOf<BaseItemDto> = []
    var isLoadingRelatedHubs = false
    var relatedHubsErrorMessage: String?
    var cast: [DetailCastMember] = []

    var seasons: [BaseItemDto] = []
    var selectedSeasonID: String?
    var episodes: IdentifiedArrayOf<BaseItemDto> = []
    var isLoadingSeasons = false
    var isLoadingEpisodes = false
    var seasonsErrorMessage: String?
    var episodesErrorMessage: String?

    /// Episode to bring into view, when the page opens from that episode's card.
    let focusEpisode: BaseItemDto?
    /// Episode the row scrolls to and rings: the one the page opened from, then the one that just played.
    var rowFocusEpisodeID: String?

    // Box sets.
    var boxSetItems: IdentifiedArrayOf<BaseItemDto> = []
    var isLoadingMoreBoxSetItems = false
    var lastBoxSetPageWasFull = false
    static let boxSetPageSize = 48
    static let similarCacheSeconds: TimeInterval = 3_600
    /// Sorted playable box-set items, rebuilt when a page loads so reads do not sort.
    /// Internal so the box-set extension can fill it.
    @ObservationIgnored var boxSetPlayable: [BaseItemDto]?

    // Tracks and versions.
    var versions: [MediaSourceInfo] = []
    var selectedVersionID: String?
    var automaticVersionID: String?
    var hasVersionPreference = false
    var audioTracks: IdentifiedArrayOf<DetailTrack> = []
    var subtitleTracks: IdentifiedArrayOf<DetailTrack> = []
    var selectedAudioStreamIndex: Int?
    var selectedSubtitleStreamIndex: Int?
    var isLoadingTracks = false
    var trackItemID: String?
    var requestedTrackItemID: String?
    var trackMediaItem: BaseItemDto?
    var tracksLoaded = false

    // Watched and favorite writes.
    var updatingPlayedIDs: Set<String> = []
    var updatingFavoriteIDs: Set<String> = []
    var favoriteOverrides: [String: Bool] = [:]

    var playbackTarget: PlaybackTarget?

    var appState: AppState?

    var shelfIdentity: (server: String, user: String)? {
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

    var client: JellyfinClient? { appState?.client }
    var userID: String? { appState?.currentUser?.id }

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

        if item.type == .series {
            await loadNextEpisode()
            rowFocusEpisodeID = focusEpisode?.id ?? nextEpisode?.id
            await loadSeasons(preserveSelection: false)
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
            if let target = nextEpisode ?? episodes.first {
                applyTracksIfAvailable(for: target)
            }
        } else if item.type == .season {
            let seasonID = item.id
            applyTracksIfAvailable(for: item)
            if let seasonID {
                await loadEpisodes(seasonID: seasonID)
            }
        } else {
            applyTracksIfAvailable(for: item)
        }

        _ = await related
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
                applyTracksIfAvailable(for: target)
            }
        } else if item.type == .season {
            if let seasonID = item.id {
                await loadEpisodes(seasonID: seasonID)
            }
            applyTracksIfAvailable(for: item)
        } else {
            applyTracksIfAvailable(for: item)
        }
        if item.type == .boxSet {
            await loadBoxSetItems()
        }
    }

    // MARK: - Derived hero and action state

    var playLabel: String {
        DetailPlaybackPolicy.playLabel(for: item, target: playTarget)
    }

    var playActionTitle: String {
        DetailPlaybackPolicy.playActionTitle(for: playTarget)
    }

    /// The item the Play button starts.
    var playTarget: BaseItemDto? {
        if item.type == .boxSet {
            return nextBoxSetItem
        }
        return DetailPlaybackPolicy.playTarget(
            item: item,
            nextEpisode: nextEpisode,
            episodes: episodes,
            boxSetItems: []
        )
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

    private var watchActionState: DetailPlaybackPolicy.WatchActionState {
        DetailPlaybackPolicy.watchActionState(
            isPlayed: item.detailIsPlayed,
            hasProgress: item.detailHasProgress
        )
    }

    var isPlayed: Bool {
        watchActionState.isPlayed
    }

    var hasProgress: Bool {
        watchActionState.hasProgress
    }

    var shouldShowBothWatchActions: Bool {
        watchActionState.showsBothActions
    }

    var watchActionIcon: String {
        watchActionState.icon
    }

    var watchActionTitle: String {
        watchActionState.title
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
        DetailPlaybackPolicy.isFavorite(
            target: target,
            rootItem: item,
            rootIsFavorite: isFavorite,
            overrides: favoriteOverrides
        )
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

}

@MainActor
extension ItemDetailModel {

    // MARK: - Watched and favorite actions

    func toggleWatchStatus() {
        let played = watchActionState.toggleSetsPlayed
        Task { await setPlayed(item, played: played) }
    }

    func markWatched() {
        Task { await setPlayed(item, played: true) }
    }

    func markUnwatched() {
        Task { await setPlayed(item, played: false) }
    }

    func setPlayed(_ target: BaseItemDto, played: Bool) async {
        guard let client, let id = target.id, let userID, !updatingPlayedIDs.contains(id) else { return }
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
                episodes[id: id]?.userData = userData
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
        Task { await setPlayed(
            episode,
            played: DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: episode.detailIsPlayed)
        ) }
    }

    func reloadEpisodesAfterWatchChange() async {
        if item.type == .series {
            await loadNextEpisode()
            await loadSeasons(preserveSelection: true)
            if let selectedSeasonID {
                await loadEpisodes(seasonID: selectedSeasonID)
            }
            if let target = nextEpisode ?? episodes.first {
                applyTracksIfAvailable(for: target)
            }
        } else if let seasonID = item.id {
            await loadEpisodes(seasonID: seasonID)
        }
    }

    func toggleFavorite() {
        Task { await toggleFavorite(for: item) }
    }

    func toggleFavorite(for target: BaseItemDto) async {
        guard let client, let id = target.id, let userID, !updatingFavoriteIDs.contains(id) else { return }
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
            } else {
                episodes[id: id]?.userData?.isFavorite = newValue
            }
            await appState?.mirror.markLocalUserData(itemID: id, isFavorite: newValue)
            appState?.notifyFavoriteChanged()
        } catch {
            favoriteActionErrorMessage = "Couldn’t save the favorite."
        }
    }

}
