//
//  PlaybackSession.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI
import Nuke
import UIKit

/// Resolves streams with the server, drives the player engine, picks tracks and reports progress.
/// The player view renders its own controls on top of this.
@MainActor
final class PlaybackSession: ObservableObject {
    let controller = PlayerEngineController()

    @Published private(set) var currentItem: BaseItemDto
    @Published private(set) var isLoaded = false
    @Published private(set) var didFailToResolve = false
    /// Set when playback ran out with nothing queued, so the view can dismiss itself.
    @Published private(set) var isFinished = false
    @Published private(set) var audioStreams: [MediaStream] = []
    @Published private(set) var selectedAudioStreamIndex: Int?
    @Published private(set) var subtitleStreams: [MediaStream] = []
    @Published private(set) var selectedSubtitleStreamIndex: Int?
    @Published private(set) var introRange: ClosedRange<TimeInterval>?
    @Published private(set) var outroRange: ClosedRange<TimeInterval>?
    @Published private(set) var trickplay: TrickplayProvider?
    @Published private(set) var currentMediaSourceID: String?

    private let initialItemID: String?
    private let initialMediaSourceID: String?
    private let initialAudioStreamIndex: Int?
    private let initialSubtitleOverride: PlaybackSubtitleOverride?
    private let queue: [BaseItemDto]
    private let initialQueueIndex: Int
    private var queueIndex: Int
    private let startTicks: Int
    private var playMethod: PlayMethod = .directPlay
    private var burnedInSubtitleStreamIndex: Int?
    private var activeItemID: String?
    /// Next episode's PlaybackInfo, asked for near the end so the swap needs no request.
    private var warmedNextEpisode: (itemID: String, info: PlaybackInfoResponse)?
    private var isWarmingNextEpisode = false
    private var currentPlaySessionID: String?
    /// Last position sent for the item that plays, so a stop off a cold clock keeps the resume point.
    private var lastReportedSeconds: TimeInterval = 0
    private var didFallBackToTranscode = false
    private var currentMediaSource: MediaSourceInfo?

    private var appState: AppState?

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
    }

    private var client: JellyfinClient? { appState?.client }
    private var userID: String? { appState?.currentUser?.id }

    // MARK: - Lifecycle

    /// Loads whatever `currentItem` is. Call from `.task(id: currentItem.id)` so moving to the next episode reloads.
    func loadCurrentItem() async {
        isLoaded = false
        didFailToResolve = false
        didFallBackToTranscode = false
        introRange = nil
        outroRange = nil
        lastReportedSeconds = 0
        warmedNextEpisode = nil
        selectedSubtitleStreamIndex = nil
        burnedInSubtitleStreamIndex = nil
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
        appState?.remoteControl.unregister(self)
        reportStopped(seconds: controller.currentSeconds)
        controller.stop()
    }

    /// Asks the view to dismiss, which ends the session.
    func close() {
        isFinished = true
    }

    // MARK: - Display

    var title: String {
        if currentItem.type == .episode, let seriesName = currentItem.seriesName {
            return seriesName
        }
        return currentItem.name ?? ""
    }

    var subtitle: String? {
        guard currentItem.type == .episode else { return nil }
        let season = currentItem.parentIndexNumber ?? 1
        let episode = currentItem.indexNumber ?? 1
        return "S\(season):E\(episode) \(currentItem.name ?? "")"
    }

    private var isTranscoded: Bool { playMethod == .transcode }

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
            isSubtitleBurnedIn: burnedInSubtitleStreamIndex != nil && burnedInSubtitleStreamIndex == selectedSubtitleStreamIndex
        )
    }

    // MARK: - End of playback

    private func handlePlaybackEnded() {
        reportStopped(seconds: controller.currentSeconds)
        activeItemID = nil
        Task {
            if let next = await fetchNextItem() {
                currentItem = next
            } else {
                isFinished = true
            }
        }
    }

    /// The engine can decode almost anything, so a direct-play failure usually means a broken file or an unreachable static stream.
    /// Give the server one chance to transcode before giving up.
    private func handlePlaybackFailed() {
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

    private func fetchNextItem() async -> BaseItemDto? {
        queue.isEmpty ? await fetchNextEpisode() : nextQueuedItem()
    }

    private func nextQueuedItem() -> BaseItemDto? {
        while queueIndex + 1 < queue.count {
            queueIndex += 1
            if queue[queueIndex].id != currentItem.id { return queue[queueIndex] }
        }
        return nil
    }

    private func fetchNextEpisode() async -> BaseItemDto? {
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

    private var trackPreferences: TrackPreferences? {
        TrackPreferences(userID: userID)
    }

    private func requiresBurnIn(_ stream: MediaStream) -> Bool {
        stream.isTextSubtitleStream == false
    }

    private func subtitleSelection(for stream: MediaStream?) -> PlayerEngineController.SubtitleSelection {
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

    private func externalSubtitleURL(for stream: MediaStream) -> URL? {
        guard let client else { return nil }
        if let deliveryURL = stream.deliveryURL, stream.deliveryMethod == .external {
            return resolvedServerURL(path: deliveryURL, client: client)
        }
        guard let itemID = currentItem.id, let mediaSourceID = currentMediaSourceID, let index = stream.index else { return nil }
        let format = ["ass", "ssa"].contains(stream.codec?.lowercased() ?? "") ? "ass" : "srt"
        return resolvedServerURL(path: "/Videos/\(itemID)/\(mediaSourceID)/Subtitles/\(index)/0/Stream.\(format)", client: client)
    }

    // MARK: - Playback resolution

    private static let maxStreamingBitrate = 200_000_000

    private static let deviceProfile = DeviceProfile(
        directPlayProfiles: [
            DirectPlayProfile(
                container: [
                    "mkv", "webm", "mp4", "m4v", "mov", "avi", "divx", "xvid", "ts", "m2ts", "mts", "mpegts",
                    "mpg", "mpeg", "vob", "flv", "wmv", "asf", "3gp", "3g2", "ogv", "ogm", "ogg", "rm", "rmvb",
                    "dv", "mxf", "wtv", "nut", "f4v", "hls",
                ].joined(separator: ","),
                type: .video
            ),
            DirectPlayProfile(type: .audio),
        ],
        maxStaticBitrate: maxStreamingBitrate,
        maxStreamingBitrate: maxStreamingBitrate,
        subtitleProfiles: subtitleProfiles,
        transcodingProfiles: [
            TranscodingProfile(
                protocol: .hls,
                audioCodec: "aac,ac3,eac3,mp3,flac,opus",
                container: "ts",
                context: .streaming,
                maxAudioChannels: "8",
                minSegments: 1,
                type: .video,
                videoCodec: "hevc,h264"
            ),
        ]
    )

    private static let textSubtitleFormats = ["ass", "ssa", "srt", "subrip", "vtt", "webvtt", "sub", "smi", "ttml", "mov_text"]
    private static let imageSubtitleFormats = ["pgs", "pgssub", "dvdsub", "dvbsub", "vobsub", "xsub"]

    private static let subtitleProfiles: [SubtitleProfile] =
        (textSubtitleFormats + imageSubtitleFormats).map { SubtitleProfile(format: $0, method: .embed) }
        + textSubtitleFormats.map { SubtitleProfile(format: $0, method: .external) }
        + imageSubtitleFormats.map { SubtitleProfile(format: $0, method: .encode) }

    private func resolvePlayback(
        atTicks ticks: Int,
        audioStreamIndex: Int? = nil,
        subtitleStreamIndex: Int? = nil,
        subtitleOverride: PlaybackSubtitleOverride? = nil,
        mediaSourceID: String? = nil,
        applyServerDefaults: Bool = false
    ) async {
        guard let client, let itemID = currentItem.id else {
            didFailToResolve = true
            return
        }

        let allowDirect = !didFallBackToTranscode
        let requestSubtitleIndex: Int? = switch subtitleOverride {
        case .off: -1
        case let .stream(index): index
        case nil: subtitleStreamIndex
        }
        // A warmed answer already exists for a fresh start of the next episode.
        let warmed = warmedNextEpisode.flatMap { warmed -> PlaybackInfoResponse? in
            warmed.itemID == itemID && ticks == 0 && mediaSourceID == nil
                && audioStreamIndex == nil && requestSubtitleIndex == nil && allowDirect
                ? warmed.info : nil
        }
        do {
            let info: PlaybackInfoResponse
            if let warmed {
                info = warmed
            } else {
                info = try await client.send(Paths.getPostedPlaybackInfo(
                itemID: itemID,
                parameters: .init(
                    userID: userID,
                    maxStreamingBitrate: Self.maxStreamingBitrate,
                    startTimeTicks: ticks,
                    audioStreamIndex: audioStreamIndex,
                    subtitleStreamIndex: requestSubtitleIndex,
                    mediaSourceID: mediaSourceID,
                    enableDirectPlay: allowDirect,
                    enableDirectStream: allowDirect,
                    enableTranscoding: true,
                    allowVideoStreamCopy: true,
                    allowAudioStreamCopy: true
                ),
                PlaybackInfoDto(
                    allowAudioStreamCopy: true,
                    allowVideoStreamCopy: true,
                    audioStreamIndex: audioStreamIndex,
                    deviceProfile: Self.deviceProfile,
                    enableDirectPlay: allowDirect,
                    enableDirectStream: allowDirect,
                    enableTranscoding: true,
                    maxStreamingBitrate: Self.maxStreamingBitrate,
                    mediaSourceID: mediaSourceID,
                    startTimeTicks: ticks,
                    subtitleStreamIndex: requestSubtitleIndex,
                    userID: userID
                )
                )).value
            }
            guard let mediaSource = info.mediaSources?.first, let mediaSourceID = mediaSource.id else {
                print("Pelagica playback: no media source in PlaybackInfo response for item \(itemID)")
                didFailToResolve = true
                return
            }

            let url: URL?
            let method: PlayMethod
            if allowDirect, mediaSource.isSupportsDirectPlay == true || mediaSource.isSupportsDirectStream == true {
                let request = Paths.getVideoStream(itemID: itemID, parameters: .init(
                    container: mediaSource.container,
                    isStatic: true,
                    playSessionID: info.playSessionID,
                    mediaSourceID: mediaSourceID
                ))
                url = client.url(with: request, queryAPIKey: true)
                method = mediaSource.isSupportsDirectPlay == true ? .directPlay : .directStream
            } else if let transcodingPath = mediaSource.transcodingURL {
                url = resolvedServerURL(path: transcodingPath, client: client)
                method = .transcode
            } else {
                url = nil
                method = .transcode
            }

            guard let url else {
                print("""
                Pelagica playback: could not build a stream URL (container: \(mediaSource.container ?? "nil"), \
                supportsDirectPlay: \(String(describing: mediaSource.isSupportsDirectPlay)), \
                transcodingURL: \(mediaSource.transcodingURL ?? "nil"))
                """)
                didFailToResolve = true
                return
            }
            print("Pelagica playback: \(method.rawValue) via \(url.absoluteString)")

            let mediaStreams = mediaSource.mediaStreams ?? []
            audioStreams = mediaStreams.filter { $0.type == .audio }
            subtitleStreams = mediaStreams.filter { $0.type == .subtitle }
            let serverAudioIndex = mediaSource.defaultAudioStreamIndex ?? audioStreams.first?.index
            selectedAudioStreamIndex = audioStreamIndex ?? serverAudioIndex
            if let subtitleOverride {
                switch subtitleOverride {
                case .off:
                    selectedSubtitleStreamIndex = nil
                case let .stream(index):
                    selectedSubtitleStreamIndex = subtitleStreams.contains { $0.index == index } ? index : nil
                }
            } else if applyServerDefaults {
                let defaultIndex = mediaSource.defaultSubtitleStreamIndex ?? -1
                selectedSubtitleStreamIndex = subtitleStreams.contains { $0.index == defaultIndex } ? defaultIndex : nil

                let remembered = trackPreferences?.resolve(for: currentItem, audioStreams: audioStreams, subtitleStreams: subtitleStreams)
                if let audioIndex = remembered?.audioIndex {
                    selectedAudioStreamIndex = audioIndex
                }
                switch remembered?.subtitle {
                case .off: selectedSubtitleStreamIndex = nil
                case .stream(let index): selectedSubtitleStreamIndex = index
                case nil: break
                }

                // A transcode bakes in its audio track and image subtitles, so request a new one for remembered choices
                let rememberedSubtitle = subtitleStreams.first { $0.index == selectedSubtitleStreamIndex }
                let needsBurnIn = remembered?.subtitle != nil && rememberedSubtitle.map(requiresBurnIn) == true
                if method == .transcode, selectedAudioStreamIndex != serverAudioIndex || needsBurnIn {
                    await resolvePlayback(
                        atTicks: ticks,
                        audioStreamIndex: selectedAudioStreamIndex,
                        subtitleStreamIndex: needsBurnIn ? selectedSubtitleStreamIndex : nil,
                        mediaSourceID: mediaSourceID
                    )
                    return
                }
            }

            activeItemID = itemID
            currentMediaSourceID = mediaSourceID
            currentMediaSource = mediaSource
            currentPlaySessionID = info.playSessionID
            playMethod = method
            if method == .transcode {
                if let subtitleOverride {
                    if case let .stream(index) = subtitleOverride,
                       let stream = subtitleStreams.first(where: { $0.index == index }),
                       requiresBurnIn(stream) {
                        burnedInSubtitleStreamIndex = index
                    } else {
                        burnedInSubtitleStreamIndex = nil
                    }
                } else {
                    burnedInSubtitleStreamIndex = subtitleStreamIndex
                }
            } else {
                burnedInSubtitleStreamIndex = nil
            }

            var selectedSubtitle = subtitleStreams.first { $0.index == selectedSubtitleStreamIndex }
            if method == .transcode, applyServerDefaults, subtitleOverride == nil, let stream = selectedSubtitle, requiresBurnIn(stream) {
                // A default image subtitle can't be attached to a transcode after the fact
                selectedSubtitle = nil
                selectedSubtitleStreamIndex = nil
            }

            controller.load(
                url: url,
                startSeconds: Double(ticks) / 10_000_000,
                knownDurationSeconds: currentItem.runTimeTicks.map { Double($0) / 10_000_000 },
                mediaStreams: method == .transcode ? [] : mediaStreams,
                audioStream: method == .transcode ? nil : audioStreams.first { $0.index == selectedAudioStreamIndex },
                subtitle: subtitleSelection(for: selectedSubtitle),
                capsProbe: method != .transcode
            )
            controller.setNowPlayingMetadata(title: title, subtitle: subtitle, overview: currentItem.overview)
            isLoaded = true
            reportPlaybackStarted(positionTicks: ticks)
        } catch {
            print("Pelagica playback: PlaybackInfo request failed for item \(itemID): \(error)")
            didFailToResolve = true
        }
    }

    private func fetchSkippableSegments() async {
        guard let client, let itemID = currentItem.id else { return }
        do {
            let result = try await client.send(Paths.getItemSegments(itemID: itemID, includeSegmentTypes: [.intro, .outro])).value
            for segment in result.items ?? [] {
                guard
                    let startTicks = segment.startTicks,
                    let endTicks = segment.endTicks,
                    endTicks > startTicks
                else { continue }
                let range = (Double(startTicks) / 10_000_000) ... (Double(endTicks) / 10_000_000)
                switch segment.type {
                case .intro: introRange = range
                case .outro: outroRange = range
                default: break
                }
            }
        } catch {
        }
    }

    /// Call from `.task(id: currentMediaSourceID)`.
    func loadTrickplay() async {
        trickplay = nil
        guard let client, let itemID = currentItem.id, let mediaSourceID = currentMediaSourceID else { return }
        var source = currentItem
        if source.trickplay == nil {
            guard let fetched = try? await client.send(Paths.getItem(itemID: itemID, userID: userID)).value else { return }
            source = fetched
        }
        guard !Task.isCancelled else { return }
        trickplay = TrickplayProvider(item: source, mediaSourceID: mediaSourceID, client: client)
    }

    private func loadNowPlayingArtwork() async {
        guard let client, let id = currentItem.id else { return }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(fillWidth: 640, fillHeight: 960, tag: currentItem.imageTags?["Primary"])
        )
        guard let url = client.url(with: request, queryAPIKey: true) else { return }
        // The image pipeline, not a fresh download: a poster already on disk and in memory is used
        // as it is, and the decode happens on Nuke's queues.
        guard let artworkRequest = ArtworkImage.request(for: url) else { return }
        guard let image = try? await ImagePipeline.shared.image(for: artworkRequest) else { return }
        controller.setNowPlayingArtwork(image)
    }

    private func resolvedServerURL(path: String, client: JellyfinClient) -> URL? {
        guard var components = URLComponents(string: path) else { return nil }
        let hasAPIKey = components.queryItems?.contains { $0.name.lowercased() == "api_key" } ?? false
        if !hasAPIKey, let token = client.accessToken {
            components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "api_key", value: token)]
        }
        return components.url(relativeTo: client.configuration.url)?.absoluteURL
    }

    // MARK: - Playback reporting

    private func reportPlaybackStarted(positionTicks: Int) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        lastReportedSeconds = Double(positionTicks) / 10_000_000
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: true,
            isPaused: false,
            // The item carries the real runtime, which the server uses for its 80% played mark.
            item: currentItem,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playMethod: playMethod,
            playSessionID: currentPlaySessionID,
            positionTicks: positionTicks,
            subtitleStreamIndex: selectedSubtitleStreamIndex
        )
        Task {
            _ = try? await client.send(Paths.reportPlaybackStart(state))
        }
    }

    private func reportProgress(seconds: TimeInterval, isPaused: Bool) {
        warmNextEpisodeIfNeeded(at: seconds)
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        // A position of 0 is the item's own resume point, so a pause before the first tick must not send it.
        guard seconds > 0 else { return }
        lastReportedSeconds = seconds
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: true,
            isPaused: isPaused,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playMethod: playMethod,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(seconds * 10_000_000),
            subtitleStreamIndex: selectedSubtitleStreamIndex
        )
        let positionTicks = Int(seconds * 10_000_000)
        let appState = appState
        Task {
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            _ = try? await client.send(Paths.reportPlaybackProgress(state))
        }
    }

    /// Asks for the next episode's PlaybackInfo while this one still plays, so the change costs no
    /// request and no wait. Episodes only, in the last 90 seconds.
    private func warmNextEpisodeIfNeeded(at seconds: TimeInterval) {
        guard !isWarmingNextEpisode, warmedNextEpisode == nil, currentItem.type == .episode,
              let client,
              let runtime = currentItem.runTimeTicks.map({ Double($0) / 10_000_000 }), runtime > 0,
              runtime - seconds <= 90
        else { return }
        isWarmingNextEpisode = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.isWarmingNextEpisode = false }
            guard let next = await self.fetchNextEpisode(), let id = next.id else { return }
            let info = try? await client.send(Paths.getPostedPlaybackInfo(
                itemID: id,
                parameters: .init(
                    userID: self.userID,
                    maxStreamingBitrate: Self.maxStreamingBitrate,
                    startTimeTicks: 0,
                    enableDirectPlay: true,
                    enableDirectStream: true,
                    enableTranscoding: true,
                    allowVideoStreamCopy: true,
                    allowAudioStreamCopy: true
                ),
                PlaybackInfoDto(
                    allowAudioStreamCopy: true,
                    allowVideoStreamCopy: true,
                    deviceProfile: Self.deviceProfile,
                    enableDirectPlay: true,
                    enableDirectStream: true,
                    enableTranscoding: true,
                    maxStreamingBitrate: Self.maxStreamingBitrate,
                    userID: self.userID
                )
            )).value
            if let info { self.warmedNextEpisode = (id, info) }
        }
    }

    private func reportStopped(seconds: TimeInterval) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        // A player torn down before its first tick reads 0. Zero would wipe the resume point, so send the
        // last position the server already knows instead.
        var position = seconds > 0 ? seconds : lastReportedSeconds
        // Stopping in the credits means the title is over. That playhead can sit short of the server's
        // played line, which leaves the title half watched, so report the end of the title.
        if let outroRange, outroRange.contains(position) {
            let runtime = currentItem.runTimeTicks.map { Double($0) / 10_000_000 } ?? 0
            position = runtime > outroRange.upperBound ? runtime : outroRange.upperBound
        }
        let info = PlaybackStopInfo(
            item: currentItem,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(position * 10_000_000)
        )
        let appState = appState
        let positionTicks = Int(position * 10_000_000)
        Task {
            _ = try? await client.send(Paths.reportPlaybackStopped(info))
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            appState?.notifyWatchStateChanged()
        }
    }
}
