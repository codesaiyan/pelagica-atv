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
    @Published var item: BaseItemDto
    @Published var nextEpisode: BaseItemDto?
    @Published var isFavorite: Bool
    @Published var isLoading = false
    @Published var isUpdatingFavorite = false
    @Published var favoriteActionErrorMessage: String?
    @Published var watchActionErrorMessage: String?
    @Published var similarItems: [BaseItemDto] = []
    @Published var isLoadingRelatedHubs = false
    @Published var relatedHubsErrorMessage: String?
    @Published var cast: [DetailCastMember] = []

    @Published var seasons: [BaseItemDto] = []
    @Published var selectedSeasonID: String?
    @Published var episodes: [BaseItemDto] = []
    @Published var isLoadingSeasons = false
    @Published var isLoadingEpisodes = false
    @Published var seasonsErrorMessage: String?
    @Published var episodesErrorMessage: String?

    /// Episode to bring into view, when the page opens from that episode's card.
    let focusEpisode: BaseItemDto?
    /// Episode the row scrolls to and rings: the one the page opened from, then the one that just played.
    @Published var rowFocusEpisodeID: String?

    // Box sets.
    @Published var boxSetItems: [BaseItemDto] = []
    @Published var isLoadingMoreBoxSetItems = false
    var lastBoxSetPageWasFull = false
    static let boxSetPageSize = 48

    // Tracks and versions.
    @Published var versions: [MediaSourceInfo] = []
    @Published var selectedVersionID: String?
    @Published var automaticVersionID: String?
    @Published var hasVersionPreference = false
    @Published var audioTracks: [DetailTrack] = []
    @Published var subtitleTracks: [DetailTrack] = []
    @Published var selectedAudioStreamIndex: Int?
    @Published var selectedSubtitleStreamIndex: Int?
    @Published var isLoadingTracks = false
    @Published var trackItemID: String?
    var requestedTrackItemID: String?
    var trackMediaItem: BaseItemDto?
    var tracksLoaded = false

    // Watched and favorite writes.
    var updatingPlayedIDs: Set<String> = []
    var updatingFavoriteIDs: Set<String> = []
    var favoriteOverrides: [String: Bool] = [:]

    @Published var playbackTarget: PlaybackTarget?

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
    var playTarget: BaseItemDto? {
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

}

@MainActor
extension ItemDetailModel {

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

    func reloadEpisodesAfterWatchChange() async {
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

}
