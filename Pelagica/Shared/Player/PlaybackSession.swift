//
//  PlaybackSession.swift
//  Pelagica
//

import AetherEngine
import Foundation
import Get
import JellyfinAPI
import Nuke
import Observation

/// Resolves streams with the server, drives the player engine, picks tracks and reports progress.
/// The player view renders its own controls on top of this.
@MainActor
@Observable
final class PlaybackSession {
    let controller = PlayerEngineController()

    var currentItem: BaseItemDto
    var isLoaded = false
    var didFailToResolve = false
    /// Set when playback ran out with nothing queued, so the view can dismiss itself.
    var isFinished = false
    var audioStreams: [MediaStream] = []
    var selectedAudioStreamIndex: Int?
    var subtitleStreams: [MediaStream] = []
    var selectedSubtitleStreamIndex: Int?
    var selectedSecondarySubtitleStreamIndex: Int?
    var introRange: ClosedRange<TimeInterval>?
    var outroRange: ClosedRange<TimeInterval>?
    var recapRange: ClosedRange<TimeInterval>?
    var commercialRanges: [ClosedRange<TimeInterval>] = []
    let scrubPreview = ScrubPreviewProvider()
    @ObservationIgnored var frameExtractor: FrameExtractor?
    @ObservationIgnored var isScrubPreviewActive = false
    /// The viewer's upscaling choice for this video, nil while it follows the setting.
    /// Survives same-item reloads, resets on item switch and player close.
    var upscalingOverride: Bool?
    @ObservationIgnored var upscaleToggleTask: Task<Void, Never>?
    /// Which toggle owns `upscaleToggleTask`, so a cancelled one finishing late cannot clear a newer one.
    @ObservationIgnored var upscaleToggleGeneration = 0
    var currentMediaSourceID: String?

    let initialItemID: String?
    let initialMediaSourceID: String?
    let initialAudioStreamIndex: Int?
    let initialSubtitleOverride: PlaybackSubtitleOverride?
    let queue: [BaseItemDto]
    let initialQueueIndex: Int
    var queueIndex: Int
    let startTicks: Int
    var playMethod: PlayMethod = .directPlay
    var burnedInSubtitleStreamIndex: Int?
    var activeItemID: String?
    /// Next episode's PlaybackInfo, asked for near the end so the swap needs no request.
    @ObservationIgnored var warmedNextEpisode: (itemID: String, info: PlaybackInfoResponse)?
    @ObservationIgnored var isWarmingNextEpisode = false
    /// Resolved successor for this item, from the queue or the series episode list.
    var nextItem: BaseItemDto?
    @ObservationIgnored var hasResolvedNextItem = false
    @ObservationIgnored var nextQueueIndex: Int?
    var showNextEpisodePrompt = false
    var nextEpisodeCountdownRemaining = 0
    var nextEpisodeCountdownTotal = 0
    var isNextEpisodeCountdownActive = false
    var nextEpisodeCancelled = false
    var nextEpisodePromptDismissed = false
    @ObservationIgnored var lastPlaybackTimeForNextEpisode: TimeInterval = 0
    @ObservationIgnored var isAdvancingNextEpisode = false
    @ObservationIgnored var nextEpisodeCountdownTask: Task<Void, Never>?
    @ObservationIgnored var nextEpisodeWarmGeneration = 0
    var currentPlaySessionID: String?
    /// Last position sent for the item that plays, so a stop off a cold clock keeps the resume point.
    var lastReportedSeconds: TimeInterval = 0
    var didFallBackToTranscode = false
    var currentMediaSource: MediaSourceInfo?

    // MARK: - Subtitle search and deletion

    enum SubtitleSearchState: Equatable {
        case idle
        case loading
        case results([RemoteSubtitleInfo])
        case empty
        case downloading(id: String)
        case error(String)
        /// Download accepted but the track was not attached by the time polling stopped (slow CDN).
        /// "Try again" re-checks without re-issuing the download.
        case downloadTimedOut(
            info: RemoteSubtitleInfo,
            before: [SubtitleStreamSignature],
            message: String
        )
    }

    enum SubtitleDeleteState: Equatable {
        case hidden
        case confirm(streamIndex: Int)
        case deleting
        case error(String)
    }

    var subtitleSearchVisible = false
    var subtitleSearchState: SubtitleSearchState = .idle
    /// Three-letter ISO language for the next search, seeded from the device language.
    var subtitleSearchLanguage = "eng"
    /// Bumped by every search and by dismissing the overlay; a late result that finds it moved is stale.
    @ObservationIgnored var subtitleSearchGeneration = 0
    var subtitleDeleteState: SubtitleDeleteState = .hidden

    var appState: AppState?

    /// One report waiting for the serial reporter.
    enum PendingReport {
        case started(client: JellyfinClient, state: PlaybackStateInfo)
        case progress(
            client: JellyfinClient,
            appState: AppState?,
            state: PlaybackStateInfo,
            itemID: String,
            positionTicks: Int
        )
        case stopped(
            client: JellyfinClient,
            appState: AppState?,
            info: PlaybackStopInfo,
            itemID: String,
            positionTicks: Int
        )
    }

    /// Internal so the reporting extension can drive the queue.
    @ObservationIgnored var pendingReports: [PendingReport] = []
    @ObservationIgnored var reportTask: Task<Void, Never>?

    init(
        item: BaseItemDto,
        startTicks: Int = 0,
        mediaSourceID: String? = nil,
        audioStreamIndex: Int? = nil,
        subtitleOverride: PlaybackSubtitleOverride? = nil,
        queue: [BaseItemDto] = [],
        queueIndex: Int = 0
    ) {
        currentItem = item
        initialItemID = item.id
        initialMediaSourceID = mediaSourceID
        initialAudioStreamIndex = audioStreamIndex
        initialSubtitleOverride = subtitleOverride
        self.queue = queue
        self.queueIndex = queueIndex
        initialQueueIndex = queueIndex
        self.startTicks = startTicks
    }

    func bind(appState: AppState) {
        self.appState = appState
        appState.remoteControl.register(self)
        controller.onProgress = { [weak self] in self?.reportProgress(seconds: $0, isPaused: $1) }
        controller.onPlaybackEnded = { [weak self] in self?.handlePlaybackEnded() }
        controller.onPlaybackFailed = { [weak self] in self?.handlePlaybackFailed() }
        controller.onRestart = { [weak self] in self?.reportRestart() }
        controller.onTimeTick = { [weak self] in self?.handleTimeTick($0) }
        controller.onScrubPreviewPosition = { [weak self] in self?.handleScrubPreviewPosition($0) }
    }

    var client: JellyfinClient? { appState?.client }
    var userID: String? { appState?.currentUser?.id }

    // MARK: - Lifecycle

    /// Loads whatever `currentItem` is. Call from `.task(id: currentItem.id)` so moving to the next episode reloads.
    func loadCurrentItem() async {
        isLoaded = false
        didFailToResolve = false
        didFallBackToTranscode = false
        introRange = nil
        outroRange = nil
        recapRange = nil
        commercialRanges = []
        resetScrubPreview()
        resetUpscalingOverride()
        lastReportedSeconds = 0
        resetNextEpisodeForLoad()
        selectedSubtitleStreamIndex = nil
        selectedSecondarySubtitleStreamIndex = nil
        burnedInSubtitleStreamIndex = nil
        subtitleSearchGeneration += 1
        subtitleSearchVisible = false
        subtitleSearchState = .idle
        subtitleDeleteState = .hidden
        controller.setNowPlayingArtwork(nil)
        let isInitial = currentItem.id == initialItemID && queueIndex == initialQueueIndex
        let ticks = isInitial ? startTicks : 0
        async let playback: Void = resolvePlayback(
            atTicks: ticks,
            audioStreamIndex: isInitial ? initialAudioStreamIndex : nil,
            subtitleOverride: isInitial ? initialSubtitleOverride : nil,
            mediaSourceID: isInitial ? initialMediaSourceID : nil,
            applyServerDefaults: true
        )
        async let segments: Void = fetchSkippableSegments()
        async let artwork: Void = loadNowPlayingArtwork()
        _ = await (playback, segments, artwork)
    }

    /// Call when the player goes away.
    func end() {
        subtitleSearchGeneration += 1
        subtitleSearchVisible = false
        subtitleDeleteState = .hidden
        endNextEpisode()
        controller.onScrubPreviewPosition = nil
        resetScrubPreview()
        resetUpscalingOverride()
        appState?.remoteControl.unregister(self)
        reportStopped(seconds: controller.currentSeconds)
        controller.stop()
    }

    /// Asks the view to dismiss, which ends the session.
    func close() {
        isFinished = true
    }

    // MARK: - Display

    var titleLines: PlayerTitleLines {
        PlayerTitleLines.make(for: currentItem)
    }

    var title: String {
        titleLines.header
    }

    var subtitle: String? {
        titleLines.subtitle
    }

    var isTranscoded: Bool { playMethod == .transcode }

    var playbackInfo: PlaybackInfoDetails? {
        guard let currentMediaSource else { return nil }
        let streams = currentMediaSource.mediaStreams ?? []
        return PlaybackInfoDetails(
            playMethod: playMethod,
            mediaSource: currentMediaSource,
            playSessionID: currentPlaySessionID,
            videoStream: streams.first { $0.type == .video },
            audioStream: audioStreams.first { $0.index == selectedAudioStreamIndex },
            subtitleStream: subtitleStreams.first { $0.index == selectedSubtitleStreamIndex },
            isSubtitleBurnedIn: burnedInSubtitleStreamIndex != nil
                && burnedInSubtitleStreamIndex == selectedSubtitleStreamIndex
        )
    }

    // MARK: - End of playback

    /// The engine can decode almost anything, so a direct-play failure usually means a broken file
    /// or an unreachable static stream.
    /// Give the server one chance to transcode before giving up.
    func handlePlaybackFailed() {
        guard !isTranscoded, !didFallBackToTranscode else {
            didFailToResolve = true
            return
        }
        print("Pelagica playback: direct play failed, retrying with a server transcode")
        didFallBackToTranscode = true
        let ticks = Int(controller.currentSeconds * 10_000_000)
        Task {
            await resolvePlayback(
                atTicks: ticks,
                audioStreamIndex: selectedAudioStreamIndex,
                mediaSourceID: currentMediaSourceID
            )
        }
    }

    func fetchNextEpisode() async -> BaseItemDto? {
        guard
            currentItem.type == .episode,
            let client,
            let seriesID = currentItem.seriesID,
            let episodeID = currentItem.id
        else { return nil }

        do {
            // Only the id, the runtime and the poster tag are used here, so no overview and one
            // image type.
            let result = try await client.send(Paths.getEpisodes(
                seriesID: seriesID,
                parameters: .init(
                    userID: userID,
                    adjacentTo: episodeID,
                    imageTypeLimit: 1,
                    enableImageTypes: [.primary],
                    enableUserData: true
                )
            )).value
            guard
                let items = result.items,
                let currentIndex = items.firstIndex(where: { $0.id == episodeID })
            else { return nil }
            let nextIndex = items.index(after: currentIndex)
            guard nextIndex < items.endIndex else { return nil }
            return items[nextIndex]
        } catch {
            return nil
        }
    }

}

extension PlaybackSession {

    // MARK: - Track selection

    func selectAudioTrack(_ stream: MediaStream) {
        guard let index = stream.index, index != selectedAudioStreamIndex else { return }
        selectedAudioStreamIndex = index
        trackPreferences?.rememberAudio(stream, for: currentItem)

        if isTranscoded {
            let ticks = Int(controller.currentSeconds * 10_000_000)
            Task { await resolvePlayback(atTicks: ticks, audioStreamIndex: index, mediaSourceID: currentMediaSourceID) }
        } else {
            controller.selectAudio(stream)
        }
    }

    func selectSubtitleTrack(_ stream: MediaStream?) {
        guard stream?.index != selectedSubtitleStreamIndex else { return }
        selectedSubtitleStreamIndex = stream?.index
        trackPreferences?.rememberSubtitle(stream, for: currentItem)
        clearSecondaryIfConflicts()

        let needsBurnIn = isTranscoded && stream.map(requiresBurnIn) == true
        if needsBurnIn || burnedInSubtitleStreamIndex != nil {
            let ticks = Int(controller.currentSeconds * 10_000_000)
            Task {
                await resolvePlayback(
                    atTicks: ticks,
                    audioStreamIndex: selectedAudioStreamIndex,
                    subtitleStreamIndex: needsBurnIn ? stream?.index : nil,
                    mediaSourceID: currentMediaSourceID
                )
            }
            return
        }
        controller.selectSubtitle(subtitleSelection(for: stream))
    }

    var trackPreferences: TrackPreferences? {
        TrackPreferences(userID: userID)
    }

    func requiresBurnIn(_ stream: MediaStream) -> Bool {
        stream.isTextSubtitleStream == false
    }

    func subtitleSelection(for stream: MediaStream?) -> PlayerEngineController.SubtitleSelection {
        guard let stream else { return .off }
        if stream.index == burnedInSubtitleStreamIndex {
            return .off
        }
        if !isTranscoded, stream.isExternal != true {
            return .embedded(stream)
        }
        guard let url = externalSubtitleURL(for: stream) else { return .off }
        return .external(stream, url)
    }

    func externalSubtitleURL(for stream: MediaStream) -> URL? {
        guard let client else { return nil }
        if let deliveryURL = stream.deliveryURL, stream.deliveryMethod == .external {
            return resolvedServerURL(path: deliveryURL, client: client)
        }
        guard let itemID = currentItem.id,
            let mediaSourceID = currentMediaSourceID,
            let index = stream.index else { return nil }
        let format = ["ass", "ssa"].contains(stream.codec?.lowercased() ?? "") ? "ass" : "srt"
        return resolvedServerURL(
            path: "/Videos/\(itemID)/\(mediaSourceID)/Subtitles/\(index)/0/Stream.\(format)",
            client: client
        )
    }

}
