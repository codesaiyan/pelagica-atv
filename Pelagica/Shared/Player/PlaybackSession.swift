//
//  PlaybackSession.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI
import UIKit

/// Resolves streams with the server, drives the VLC controller, picks tracks and reports progress.
/// Each platform's player view renders its own controls on top of this.
@MainActor
final class PlaybackSession: ObservableObject {
    let controller = VLCPlayerController()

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
    @Published private(set) var versions: [MediaSourceInfo] = []
    /// Every channel in the user's sort order, loaded while a live channel plays
    @Published private(set) var liveChannels: [BaseItemDto] = []
    /// What the live channel is airing right now
    @Published private(set) var currentProgram: BaseItemDto?

    private let initialItemID: String?
    private let queue: [BaseItemDto]
    private let initialQueueIndex: Int
    private var queueIndex: Int
    private let startTicks: Int
    private var playMethod: PlayMethod = .directPlay
    private var burnedInSubtitleStreamIndex: Int?
    private var activeItemID: String?
    private var currentPlaySessionID: String?
    private var didFallBackToTranscode = false
    private var currentMediaSource: MediaSourceInfo?
    private var liveStreamID: String?
    private var liveRefreshTask: Task<Void, Never>?
    private var videoTrackProbeTask: Task<Void, Never>?

    private var appState: AppState?
    private var subtitleStyleStore: SubtitleStyleStore?

    init(item: BaseItemDto, startTicks: Int = 0, queue: [BaseItemDto] = [], queueIndex: Int = 0) {
        currentItem = item
        initialItemID = item.id
        self.queue = queue
        self.queueIndex = queueIndex
        initialQueueIndex = queueIndex
        self.startTicks = startTicks
    }

    func bind(appState: AppState, subtitleStyleStore: SubtitleStyleStore) {
        self.appState = appState
        self.subtitleStyleStore = subtitleStyleStore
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
        selectedSubtitleStreamIndex = nil
        burnedInSubtitleStreamIndex = nil
        versions = []
        controller.setNowPlayingArtwork(nil)
        if isLive {
            await loadLiveChannel()
            return
        }
        let ticks = currentItem.id == initialItemID && queueIndex == initialQueueIndex ? startTicks : 0
        async let playback: Void = resolvePlayback(atTicks: ticks, applyServerDefaults: true)
        async let segments: Void = fetchSkippableSegments()
        async let artwork: Void = loadNowPlayingArtwork()
        _ = await (playback, segments, artwork)
    }

    /// Call when the player goes away.
    func end() {
        appState?.remoteControl.unregister(self)
        reportStopped(seconds: controller.currentSeconds)
        liveRefreshTask?.cancel()
        videoTrackProbeTask?.cancel()
        closeLiveStream()
        controller.stop()
    }

    /// Asks the view to dismiss, which ends the session.
    func close() {
        isFinished = true
    }

    // MARK: - Display

    var isLive: Bool { currentItem.isLiveChannel }

    var title: String {
        if isLive {
            return [currentItem.channelDisplayNumber, currentItem.name].compactMap { $0 }.joined(separator: "  ")
        }
        if currentItem.type == .episode, let seriesName = currentItem.seriesName {
            return seriesName
        }
        return currentItem.name ?? ""
    }

    var subtitle: String? {
        if isLive { return currentProgram?.name }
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
        closeLiveStream()
        activeItemID = nil
        Task {
            if let next = await fetchNextItem() {
                currentItem = next
            } else {
                isFinished = true
            }
        }
    }

    /// VLC can decode almost anything, so a direct-play failure usually means a broken file or an unreachable static stream.
    /// Give the server one chance to transcode before giving up.
    private func handlePlaybackFailed() {
        guard !isTranscoded, !didFallBackToTranscode else {
            didFailToResolve = true
            return
        }
        print("Pelagica playback: direct play failed, retrying with a server transcode")
        didFallBackToTranscode = true
        let ticks = isLive ? 0 : Int(controller.currentSeconds * 10_000_000)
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
            let result = try await client.send(Paths.getEpisodes(
                seriesID: seriesID,
                parameters: .init(userID: userID, fields: [.overview], adjacentTo: episodeID, enableUserData: true)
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

    func selectVersion(_ source: MediaSourceInfo) {
        guard let id = source.id, id != currentMediaSourceID else { return }
        let ticks = Int(controller.currentSeconds * 10_000_000)
        didFallBackToTranscode = false
        selectedSubtitleStreamIndex = nil
        burnedInSubtitleStreamIndex = nil
        Task { await resolvePlayback(atTicks: ticks, mediaSourceID: id, applyServerDefaults: true) }
    }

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

    private func subtitleSelection(for stream: MediaStream?) -> VLCPlayerController.SubtitleSelection {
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
        mediaSourceID: String? = nil,
        applyServerDefaults: Bool = false
    ) async {
        guard let client, let itemID = currentItem.id else {
            didFailToResolve = true
            return
        }

        let allowDirect = !didFallBackToTranscode
        do {
            let info = try await client.send(Paths.getPostedPlaybackInfo(
                itemID: itemID,
                parameters: .init(
                    userID: userID,
                    maxStreamingBitrate: Self.maxStreamingBitrate,
                    startTimeTicks: ticks,
                    audioStreamIndex: audioStreamIndex,
                    subtitleStreamIndex: subtitleStreamIndex,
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
                    subtitleStreamIndex: subtitleStreamIndex,
                    userID: userID
                )
            )).value
            if mediaSourceID == nil, !isLive, let sources = info.mediaSources {
                versions = sources.count > 1 ? sources : []
            }
            var source = info.mediaSources?.first
            // A channel's source is a placeholder until the server opens the tuner stream behind it
            if isLive {
                closeLiveStream()
                if let placeholder = source, placeholder.requiresOpening == true {
                    let opened = try await client.send(Paths.openLiveStream(
                        parameters: .init(
                            openToken: placeholder.openToken,
                            userID: userID,
                            playSessionID: info.playSessionID,
                            maxStreamingBitrate: Self.maxStreamingBitrate,
                            audioStreamIndex: audioStreamIndex,
                            itemID: itemID,
                            enableDirectPlay: allowDirect,
                            enableDirectStream: allowDirect
                        ),
                        OpenLiveStreamDto(
                            audioStreamIndex: audioStreamIndex,
                            deviceProfile: Self.deviceProfile,
                            enableDirectPlay: allowDirect,
                            enableDirectStream: allowDirect,
                            itemID: itemID,
                            maxStreamingBitrate: Self.maxStreamingBitrate,
                            openToken: placeholder.openToken,
                            playSessionID: info.playSessionID,
                            userID: userID
                        )
                    )).value
                    if let openedSource = opened.mediaSource { source = openedSource }
                }
                liveStreamID = source?.liveStreamID
            }
            guard let mediaSource = source, let mediaSourceID = mediaSource.id else {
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
                    mediaSourceID: mediaSourceID,
                    liveStreamID: liveStreamID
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
            if applyServerDefaults {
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
            burnedInSubtitleStreamIndex = method == .transcode ? subtitleStreamIndex : nil

            var selectedSubtitle = subtitleStreams.first { $0.index == selectedSubtitleStreamIndex }
            if method == .transcode, applyServerDefaults, let stream = selectedSubtitle, requiresBurnIn(stream) {
                // A default image subtitle can't be attached to a transcode after the fact
                selectedSubtitle = nil
                selectedSubtitleStreamIndex = nil
            }

            controller.load(
                url: url,
                startSeconds: Double(ticks) / 10_000_000,
                knownDurationSeconds: currentItem.runTimeTicks.map { Double($0) / 10_000_000 },
                displayAspectRatio: displayAspectRatio(for: mediaStreams),
                mediaStreams: method == .transcode ? [] : mediaStreams,
                audioStream: method == .transcode ? nil : audioStreams.first { $0.index == selectedAudioStreamIndex },
                subtitle: subtitleSelection(for: selectedSubtitle),
                subtitleStyle: subtitleStyleStore?.style ?? .default,
                prefersLargestVideoTrack: isLive && method != .transcode
            )
            controller.setNowPlayingMetadata(title: title, subtitle: subtitle, overview: isLive ? currentProgram?.overview : currentItem.overview)
            probeLiveVideoTracks(url: url, method: method, container: mediaSource.container)
            isLoaded = true
            reportPlaybackStarted(positionTicks: ticks)
        } catch {
            print("Pelagica playback: PlaybackInfo request failed for item \(itemID): \(error)")
            didFailToResolve = true
        }
    }

    private func displayAspectRatio(for mediaStreams: [MediaStream]) -> String? {
        guard
            let video = mediaStreams.first(where: { $0.type == .video }),
            video.isAnamorphic == true,
            let parts = video.aspectRatio?.split(separator: ":"),
            parts.count == 2,
            let numerator = Double(parts[0]),
            let denominator = Double(parts[1]),
            numerator > 0, denominator > 0
        else { return nil }
        return "\(Int((numerator / denominator * 1000).rounded())):1000"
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
        guard !isLive, let client, let itemID = currentItem.id, let mediaSourceID = currentMediaSourceID else { return }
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
        guard
            let (data, _) = try? await URLSession.shared.data(from: url),
            let image = UIImage(data: data)
        else { return }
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

    // MARK: - Live TV

    private func loadLiveChannel() async {
        currentProgram = currentItem.currentProgram
            ?? liveChannels.first { $0.id == currentItem.id }?.currentProgram
        if let id = currentItem.id {
            RecentChannels.add(id, userID: userID)
        }
        async let playback: Void = resolvePlayback(atTicks: 0, applyServerDefaults: true)
        async let channels: Void = refreshLiveChannels()
        async let artwork: Void = loadNowPlayingArtwork()
        _ = await (playback, channels, artwork)
    }

    /// Tunes to another channel; the player view's `.task(id:)` picks up the change and loads it.
    func switchChannel(to channel: BaseItemDto) {
        guard isLive, channel.id != nil, channel.id != currentItem.id else { return }
        reportStopped(seconds: controller.currentSeconds)
        videoTrackProbeTask?.cancel()
        closeLiveStream()
        activeItemID = nil
        liveRefreshTask?.cancel()
        currentProgram = channel.currentProgram
        currentItem = channel
    }

    /// Steps through the channel list, wrapping around at either end.
    func switchChannel(by offset: Int) {
        let count = liveChannels.count
        guard count > 1, let index = liveChannels.firstIndex(where: { $0.id == currentItem.id }) else { return }
        switchChannel(to: liveChannels[((index + offset) % count + count) % count])
    }

    private func refreshLiveChannels() async {
        guard let client, isLive else { return }
        if let channels = try? await LiveTVAPI.channels(client: client, userID: userID) {
            liveChannels = LiveTVChannelOrder.sorted(channels, by: .stored)
        }
        guard isLive else { return }
        let now = Date()
        let program = liveChannels.first { $0.id == currentItem.id }?.currentProgram ?? currentProgram
        currentProgram = program.flatMap { $0.hasEnded(at: now) ? nil : $0 }
        if isLoaded {
            controller.setNowPlayingMetadata(title: title, subtitle: subtitle, overview: currentProgram?.overview)
        }
        scheduleLiveRefresh()
    }

    /// Refreshes the guide shortly after the current program ends, or every few minutes without one.
    private func scheduleLiveRefresh() {
        liveRefreshTask?.cancel()
        let untilEnd = currentProgram?.endDate.map { $0.timeIntervalSinceNow + 5 } ?? 300
        let delay = min(max(untilEnd, 30), 900)
        liveRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.refreshLiveChannels()
        }
    }

    /// Some tuners pass every rendition of a channel through as its own video track, and VLC doesn't reliably start on the best.
    /// Read their sizes from the stream so the player can switch to the largest.
    private func probeLiveVideoTracks(url: URL, method: PlayMethod, container: String?) {
        videoTrackProbeTask?.cancel()
        guard isLive, method != .transcode, container?.lowercased().contains("ts") == true else { return }
        let streamID = liveStreamID
        videoTrackProbeTask = Task { [weak self] in
            let tracks = await TransportStreamVideoProbe.probe(url: url)
            guard let self, !Task.isCancelled, self.liveStreamID == streamID else { return }
            let sizes = tracks.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.width)x\($0.value.height)" }
            print("Pelagica playback: video tracks in stream \(sizes)")
            if tracks.count > 1 {
                self.controller.setProbedVideoTracks(tracks)
            }
        }
    }

    private func closeLiveStream() {
        guard let id = liveStreamID, let client else { return }
        liveStreamID = nil
        Task {
            _ = try? await client.send(Paths.closeLiveStream(liveStreamID: id))
        }
    }

    // MARK: - Playback reporting

    private func reportPlaybackStarted(positionTicks: Int) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: !isLive,
            isPaused: false,
            itemID: itemID,
            liveStreamID: liveStreamID,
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
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: !isLive,
            isPaused: isPaused,
            itemID: itemID,
            liveStreamID: liveStreamID,
            mediaSourceID: mediaSourceID,
            playMethod: playMethod,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(seconds * 10_000_000),
            subtitleStreamIndex: selectedSubtitleStreamIndex
        )
        Task {
            _ = try? await client.send(Paths.reportPlaybackProgress(state))
        }
    }

    private func reportStopped(seconds: TimeInterval) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        let info = PlaybackStopInfo(
            itemID: itemID,
            liveStreamID: liveStreamID,
            mediaSourceID: mediaSourceID,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(seconds * 10_000_000)
        )
        let appState = appState
        Task {
            _ = try? await client.send(Paths.reportPlaybackStopped(info))
            appState?.notifyWatchStateChanged()
        }
    }
}
