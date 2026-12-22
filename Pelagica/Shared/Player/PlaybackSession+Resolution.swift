//
//  PlaybackSession+Resolution.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI
import Nuke

extension PlaybackSession {
    // MARK: - Playback resolution

    static let maxStreamingBitrate = 200_000_000

    static let deviceProfile = DeviceProfile(
        directPlayProfiles: [
            DirectPlayProfile(
                container: [
                    "mkv", "webm", "mp4", "m4v", "mov", "avi", "divx", "xvid", "ts", "m2ts", "mts", "mpegts",
                    "mpg", "mpeg", "vob", "flv", "wmv", "asf", "3gp", "3g2", "ogv", "ogm", "ogg", "rm", "rmvb",
                    "dv", "mxf", "wtv", "nut", "f4v", "hls"
                ].joined(separator: ","),
                type: .video
            ),
            DirectPlayProfile(type: .audio)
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
            )
        ]
    )

    static let textSubtitleFormats = ["ass", "ssa", "srt", "subrip", "vtt", "webvtt", "sub", "smi", "ttml", "mov_text"]
    static let imageSubtitleFormats = ["pgs", "pgssub", "dvdsub", "dvbsub", "vobsub", "xsub"]

    static let subtitleProfiles: [SubtitleProfile] =
        (textSubtitleFormats + imageSubtitleFormats).map { SubtitleProfile(format: $0, method: .embed) }
        + textSubtitleFormats.map { SubtitleProfile(format: $0, method: .external) }
        + imageSubtitleFormats.map { SubtitleProfile(format: $0, method: .encode) }

    struct PlaybackResolutionContext {
        let itemID: String
        let ticks: Int
        let audioStreamIndex: Int?
        let subtitleStreamIndex: Int?
        let subtitleOverride: PlaybackSubtitleOverride?
        let mediaSourceID: String?
        let allowDirect: Bool
        let requestSubtitleIndex: Int?
        let applyServerDefaults: Bool
    }

    struct StreamDescriptor {
        let url: URL
        let method: PlayMethod
    }

    func warmedInfo(for context: PlaybackResolutionContext) -> PlaybackInfoResponse? {
        // A warmed answer already exists for a fresh start of the next episode.
        warmedNextEpisode.flatMap { warmed -> PlaybackInfoResponse? in
            warmed.itemID == context.itemID && context.ticks == 0 && context.mediaSourceID == nil
                && context.audioStreamIndex == nil && context.requestSubtitleIndex == nil && context.allowDirect
                ? warmed.info : nil
        }
    }

    func playbackInfo(
        for context: PlaybackResolutionContext,
        warmed: PlaybackInfoResponse?,
        client: JellyfinClient
    ) async throws -> PlaybackInfoResponse {
        if let warmed { return warmed }
        return try await client.send(Paths.getPostedPlaybackInfo(
            itemID: context.itemID,
            parameters: .init(
                userID: userID,
                maxStreamingBitrate: Self.maxStreamingBitrate,
                startTimeTicks: context.ticks,
                audioStreamIndex: context.audioStreamIndex,
                subtitleStreamIndex: context.requestSubtitleIndex,
                mediaSourceID: context.mediaSourceID,
                enableDirectPlay: context.allowDirect,
                enableDirectStream: context.allowDirect,
                enableTranscoding: true,
                allowVideoStreamCopy: true,
                allowAudioStreamCopy: true
            ),
            PlaybackInfoDto(
                allowAudioStreamCopy: true,
                allowVideoStreamCopy: true,
                audioStreamIndex: context.audioStreamIndex,
                deviceProfile: Self.deviceProfile,
                enableDirectPlay: context.allowDirect,
                enableDirectStream: context.allowDirect,
                enableTranscoding: true,
                maxStreamingBitrate: Self.maxStreamingBitrate,
                mediaSourceID: context.mediaSourceID,
                startTimeTicks: context.ticks,
                subtitleStreamIndex: context.requestSubtitleIndex,
                userID: userID
            )
        )).value
    }

    func streamDescriptor(
        for context: PlaybackResolutionContext,
        mediaSource: MediaSourceInfo,
        sourceID: String,
        info: PlaybackInfoResponse,
        client: JellyfinClient
    ) -> StreamDescriptor? {
        let url: URL?
        let method: PlayMethod
        if context.allowDirect,
           mediaSource.isSupportsDirectPlay == true || mediaSource.isSupportsDirectStream == true {
            let request = Paths.getVideoStream(itemID: context.itemID, parameters: .init(
                container: mediaSource.container,
                isStatic: true,
                playSessionID: info.playSessionID,
                mediaSourceID: sourceID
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
            return nil
        }
        return StreamDescriptor(url: url, method: method)
    }

    func selectTracks(
        for context: PlaybackResolutionContext,
        mediaSource: MediaSourceInfo,
        sourceID: String,
        method: PlayMethod
    ) async -> Bool {
        let mediaStreams = mediaSource.mediaStreams ?? []
        let allAudioStreams = mediaStreams.filter { $0.type == .audio }
        audioStreams = TrackLanguage.englishAudio(in: mediaStreams)
        subtitleStreams = TrackLanguage.englishSubtitles(in: mediaStreams)
        let sourceDefaultAudioIndex = mediaSource.defaultAudioStreamIndex ?? allAudioStreams.first?.index
        let serverAudioIndex = sourceDefaultAudioIndex.flatMap { defaultIndex in
            audioStreams.first { $0.index == defaultIndex }?.index
        } ?? audioStreams.first?.index
        let pickedAudioIndex = context.audioStreamIndex.flatMap { index in
            audioStreams.contains { $0.index == index } ? index : nil
        }
        selectedAudioStreamIndex = pickedAudioIndex ?? serverAudioIndex ?? sourceDefaultAudioIndex

        if let subtitleOverride = context.subtitleOverride {
            switch subtitleOverride {
            case .off:
                selectedSubtitleStreamIndex = nil
            case let .stream(index):
                selectedSubtitleStreamIndex = subtitleStreams.contains { $0.index == index } ? index : nil
            }
        } else if context.applyServerDefaults {
            let defaultIndex = mediaSource.defaultSubtitleStreamIndex ?? -1
            selectedSubtitleStreamIndex = subtitleStreams.contains { $0.index == defaultIndex } ? defaultIndex : nil

            let remembered = trackPreferences?.resolve(
                for: currentItem,
                audioStreams: audioStreams,
                subtitleStreams: subtitleStreams
            )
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
            if method == .transcode, selectedAudioStreamIndex != sourceDefaultAudioIndex || needsBurnIn {
                await resolvePlayback(
                    atTicks: context.ticks,
                    audioStreamIndex: selectedAudioStreamIndex,
                    subtitleStreamIndex: needsBurnIn ? selectedSubtitleStreamIndex : nil,
                    mediaSourceID: sourceID
                )
                return false
            }
        }
        return true
    }

    func applyResolvedPlayback(
        for context: PlaybackResolutionContext,
        mediaSource: MediaSourceInfo,
        sourceID: String,
        info: PlaybackInfoResponse,
        descriptor: StreamDescriptor
    ) async {
        let mediaStreams = mediaSource.mediaStreams ?? []
        activeItemID = context.itemID
        currentMediaSourceID = sourceID
        currentMediaSource = mediaSource
        currentPlaySessionID = info.playSessionID
        playMethod = descriptor.method
        if descriptor.method == .transcode {
            if let subtitleOverride = context.subtitleOverride {
                if case let .stream(index) = subtitleOverride,
                   let stream = subtitleStreams.first(where: { $0.index == index }),
                   requiresBurnIn(stream) {
                    burnedInSubtitleStreamIndex = index
                } else {
                    burnedInSubtitleStreamIndex = nil
                }
            } else {
                burnedInSubtitleStreamIndex = context.subtitleStreamIndex
            }
        } else {
            burnedInSubtitleStreamIndex = nil
        }

        var selectedSubtitle = subtitleStreams.first { $0.index == selectedSubtitleStreamIndex }
        if descriptor.method == .transcode, context.applyServerDefaults, context.subtitleOverride == nil,
           let stream = selectedSubtitle, requiresBurnIn(stream) {
            // A default image subtitle can't be attached to a transcode after the fact
            selectedSubtitle = nil
            selectedSubtitleStreamIndex = nil
        }

        if let client {
            configureScrubPreview(mediaSource: mediaSource, sourceID: sourceID, client: client)
        }
        let upscaleOptions = await upscaleOptionsForLoad(client: client)
        controller.load(
            url: descriptor.url,
            startSeconds: Double(context.ticks) / 10_000_000,
            knownDurationSeconds: currentItem.runTimeTicks.map { Double($0) / 10_000_000 },
            tracks: PlayerLoadTracks(
                mediaStreams: descriptor.method == .transcode ? [] : mediaStreams,
                audioStream: descriptor.method == .transcode
                    ? nil
                    : audioStreams.first { $0.index == selectedAudioStreamIndex },
                subtitle: subtitleSelection(for: selectedSubtitle)
            ),
            upscaleOptions: upscaleOptions,
            capsProbe: descriptor.method != .transcode
        )
        controller.setNowPlayingMetadata(title: title, subtitle: subtitle, overview: currentItem.overview)
        applySelectedSecondarySubtitle()
        isLoaded = true
        reportPlaybackStarted(positionTicks: context.ticks)
    }

    func resolvePlayback(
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

        let requestSubtitleIndex: Int? = switch subtitleOverride {
        case .off: -1
        case let .stream(index): index
        case nil: subtitleStreamIndex
        }
        let context = PlaybackResolutionContext(
            itemID: itemID,
            ticks: ticks,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
            subtitleOverride: subtitleOverride,
            mediaSourceID: mediaSourceID,
            allowDirect: !didFallBackToTranscode,
            requestSubtitleIndex: requestSubtitleIndex,
            applyServerDefaults: applyServerDefaults
        )
        await resolvePlayback(context: context, client: client)
    }

    func resolvePlayback(context: PlaybackResolutionContext, client: JellyfinClient) async {
        let warmed = warmedInfo(for: context)
        do {
            let info = try await playbackInfo(for: context, warmed: warmed, client: client)
            guard let mediaSource = info.mediaSources?.first, let sourceID = mediaSource.id else {
                print("Pelagica playback: no media source in PlaybackInfo response for item \(context.itemID)")
                didFailToResolve = true
                return
            }
            guard let descriptor = streamDescriptor(
                for: context,
                mediaSource: mediaSource,
                sourceID: sourceID,
                info: info,
                client: client
            ) else {
                didFailToResolve = true
                return
            }
            print("Pelagica playback: \(descriptor.method.rawValue) via \(descriptor.url.absoluteString)")
            guard await selectTracks(
                for: context,
                mediaSource: mediaSource,
                sourceID: sourceID,
                method: descriptor.method
            ) else { return }
            await applyResolvedPlayback(
                for: context,
                mediaSource: mediaSource,
                sourceID: sourceID,
                info: info,
                descriptor: descriptor
            )
        } catch {
            print("Pelagica playback: PlaybackInfo request failed for item \(context.itemID): \(error)")
            didFailToResolve = true
        }
    }

    func fetchSkippableSegments() async {
        guard let client, let itemID = currentItem.id else { return }
        do {
            let request = Paths.getItemSegments(
                itemID: itemID,
                includeSegmentTypes: [.intro, .outro, .recap, .commercial]
            )
            let result = try await client.send(request).value
            let segments = result.items ?? []
            func range(_ segment: MediaSegmentDto) -> ClosedRange<TimeInterval>? {
                guard let startTicks = segment.startTicks else { return nil }
                let endTicks = max(startTicks, segment.endTicks ?? startTicks)
                return (Double(startTicks) / 10_000_000) ... (Double(endTicks) / 10_000_000)
            }
            introRange = segments.first { $0.type == .intro }.flatMap(range)
            recapRange = segments.first { $0.type == .recap }.flatMap(range)
            let outro = segments.filter { $0.type == .outro }
                .max { ($0.startTicks ?? 0) < ($1.startTicks ?? 0) }
            let runtime = currentItem.runTimeTicks.map { Double($0) / 10_000_000 }
            outroRange = outro.flatMap(range).flatMap { NextEpisodePolicy.endCredits($0, runtime: runtime) }
            commercialRanges = segments.filter { $0.type == .commercial }
                .sorted { ($0.startTicks ?? 0) < ($1.startTicks ?? 0) }
                .compactMap(range)
        } catch {
        }
    }

    func loadNowPlayingArtwork() async {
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

    func resolvedServerURL(path: String, client: JellyfinClient) -> URL? {
        guard var components = URLComponents(string: path) else { return nil }
        let hasAPIKey = components.queryItems?.contains { $0.name.lowercased() == "api_key" } ?? false
        if !hasAPIKey, let token = client.accessToken {
            components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "api_key", value: token)]
        }
        return components.url(relativeTo: client.configuration.url)?.absoluteURL
    }

}
