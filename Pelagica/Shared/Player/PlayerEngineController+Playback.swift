//
//  PlayerEngineController+Playback.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import JellyfinAPI
import Nuke

extension PlayerEngineController {

    func resetForLoad(
        startSeconds: TimeInterval,
        knownDurationSeconds: TimeInterval?,
        tracks: PlayerLoadTracks
    ) {
        embeddedAudioStreams = tracks.mediaStreams.filter { $0.type == .audio && $0.isExternal != true }
        embeddedSubtitleStreams = tracks.mediaStreams.filter { $0.type == .subtitle && $0.isExternal != true }
        pendingAudioStream = tracks.audioStream
        pendingSubtitle = tracks.subtitle
        didApplyInitialTracks = false
        didReachEnd = false
        hasStartedPlayback = false
        if clock.scrubSeconds != nil { onScrubPreviewPosition?(nil) }
        clock.scrubSeconds = nil
        durationSeconds = knownDurationSeconds ?? 0
        currentSeconds = startSeconds
        updateRemainingSample()
        subtitleCues = []
        maxCueSpan = 0
        allSubtitleCues = []
        secondarySubtitleCues = []
        secondaryMaxCueSpan = 0
        allSecondarySubtitleCues = []
        isLoadingSecondarySubtitles = false
        isSecondarySubtitleActive = false
        pendingSecondarySubtitle = .off
        hasPendingSecondarySubtitle = false
        externalSubtitleTrackIDs = [:]
        lastProgressReport = 0
        upscaleStatus = nil
        setBuffering(true)
    }

    // MARK: Now Playing

    func setNowPlayingMetadata(title: String, subtitle: String?, overview: String?) {
        nowPlaying.setMetadata(title: title, subtitle: subtitle, overview: overview)
        publishTimeline()
    }

    func setNowPlayingArtwork(_ image: PlatformImage?) {
        nowPlaying.setArtwork(image)
    }

    func activateNowPlaying() {
        nowPlaying.activate(handlers: .init(
            play: { [weak self] in self?.engine?.play() },
            pause: { [weak self] in self?.engine?.pause() },
            togglePlayPause: { [weak self] in self?.togglePlayPause() },
            seek: { [weak self] in self?.seek(to: $0) },
            jump: { [weak self] in self?.jump(by: $0) }
        ))
    }

    func publishTimeline() {
        nowPlaying.updateTimeline(elapsed: currentSeconds, duration: durationSeconds, isPlaying: isPlaying)
    }

    // MARK: Transport

    func togglePlayPause() {
        engine?.togglePlayPause()
    }

    func seek(to seconds: TimeInterval) {
        let clamped = PlaybackScrubPolicy.seekTarget(seconds: seconds, duration: durationSeconds)
        currentSeconds = clamped
        updateRemainingSample()
        publishTimeline()
        // A seek reports at once, so the server learns the new position even if the next tick is
        // ten seconds away. One report per second at most, so a held skip key is not a flood.
        if PlaybackScrubPolicy.shouldReport(seconds: clamped, lastReported: lastProgressReport) {
            lastProgressReport = clamped
            onProgress?(clamped, !isPlaying)
        }
        guard let engine else { return }
        Task { await engine.seek(to: clamped) }
    }

    func jump(by seconds: TimeInterval) {
        seek(to: currentSeconds + seconds)
    }

    /// Restarts the item: drops any pending scrub, seeks to the start, plays and reports zero.
    func restart() {
        cancelScrub()
        engine?.play()
        seek(to: 0)
        onRestart?()
    }

    // MARK: Scrubbing

    var isScrubbing: Bool { clock.scrubSeconds != nil }

    /// Moves the scrub position without touching playback; call `commitScrub()` to seek there
    func scrub(by seconds: TimeInterval) {
        scrub(to: (clock.scrubSeconds ?? currentSeconds) + seconds)
    }

    /// Moves the scrub position to an absolute time without touching playback; call `commitScrub()` to seek there
    func scrub(to seconds: TimeInterval) {
        clock.scrubSeconds = PlaybackScrubPolicy.seekTarget(seconds: seconds, duration: durationSeconds)
        onScrubPreviewPosition?(clock.scrubSeconds)
    }

    func commitScrub() {
        guard let target = clock.scrubSeconds else { return }
        clock.scrubSeconds = nil
        onScrubPreviewPosition?(nil)
        seek(to: target)
    }

    func cancelScrub() {
        clock.scrubSeconds = nil
        onScrubPreviewPosition?(nil)
    }

    // MARK: Tracks

    func selectAudio(_ stream: MediaStream) {
        guard didApplyInitialTracks else {
            pendingAudioStream = stream
            return
        }
        applyAudio(stream)
    }

    func selectSubtitle(_ selection: SubtitleSelection) {
        guard didApplyInitialTracks else {
            pendingSubtitle = selection
            return
        }
        applySubtitle(selection)
    }

    func applyAudio(_ stream: MediaStream) {
        guard
            let engine,
            let position = embeddedAudioStreams.firstIndex(where: { $0.index == stream.index }),
            position < engine.audioTracks.count
        else { return }
        engine.selectAudioTrack(index: engine.audioTracks[position].id)
    }

    func applySubtitle(_ selection: SubtitleSelection) {
        guard let engine else { return }
        switch selection {
        case .unchanged:
            return
        case .off:
            engine.clearSubtitle()
        case let .embedded(stream):
            guard
                let position = embeddedSubtitleStreams.firstIndex(where: { $0.index == stream.index }),
                position < engine.subtitleTracks.count
            else {
                engine.clearSubtitle()
                return
            }
            engine.selectSubtitleTrack(index: engine.subtitleTracks[position].id)
        case let .external(stream, url):
            guard let id = registerExternalSubtitle(stream, url: url) else { return }
            engine.selectSubtitleTrack(index: id)
        }
    }

    // MARK: Diagnostics

    func diagnostics() -> Diagnostics {
        guard let engine else {
            return Diagnostics(date: Date(), state: "unavailable", phase: "–", route: "–",
                               format: "–", bufferedSeconds: 0, audioDecoder: nil, streamURL: loadedURL)
        }
        return Diagnostics(
            date: Date(),
            state: String(describing: engine.state),
            phase: String(describing: engine.playbackPhase),
            route: engine.videoRoute.rawValue,
            format: String(describing: engine.videoFormat),
            bufferedSeconds: engine.bufferedPosition,
            audioDecoder: engine.activeAudioDecoder,
            streamURL: loadedURL
        )
    }

    // MARK: State updates

    func observeEngine() {
        guard let engine else { return }
        // No `receive(on:)`: AetherEngine and player.clock are @MainActor (confirmed in its
        // docs/api.md, "Isolation"), so every publisher below already arrives on the main actor.
        // A hop per tick only delays it by a runloop turn.
        engine.$state
            .sink { [weak self] in self?.handleStateChange($0) }
            .store(in: &observers)
        engine.$playbackPhase
            .sink { [weak self] in self?.handlePhaseChange($0) }
            .store(in: &observers)
        engine.clock.$currentTime
            .sink { [weak self] in self?.handleTimeChange($0) }
            .store(in: &observers)
        engine.clock.$bufferedPosition
            .sink { [weak self] buffered in
                guard let self, buffered != self.clock.bufferedSeconds else { return }
                self.clock.bufferedSeconds = buffered
            }
            .store(in: &observers)
        engine.$duration
            .sink { [weak self] duration in
                guard let self, duration > 0, duration != self.durationSeconds else { return }
                self.durationSeconds = duration
                self.updateRemainingSample()
                self.publishTimeline()
            }
            .store(in: &observers)
        engine.$activeUpscale
            .sink { [weak self] status in
                guard let self else { return }
                self.upscaleStatus = status
            }
            .store(in: &observers)
        observeSubtitleEngine(engine)
    }

    /// Every cue on screen at `sourceSeconds`.
    ///
    /// The clock ticks about ten times a second, so a scan of the whole track here would run at
    /// that rate for every title with subtitles. The cues are sorted by start time, so the first
    /// cue that starts after now is found by binary search and only the cues that can still be on
    /// screen are walked back. The walk is bounded by the longest cue in the track, measured once
    /// per track.
    func refreshSubtitleCues() {
        guard engine != nil else {
            if !subtitleCues.isEmpty { subtitleCues = [] }
            return
        }
        let all = allSubtitleCues
        guard !all.isEmpty else {
            if !subtitleCues.isEmpty { subtitleCues = [] }
            return
        }
        if maxCueSpan == 0 {
            maxCueSpan = SubtitleCuePolicy.maxSpan(
                in: all,
                startTime: \.startTime,
                endTime: \.endTime
            )
        }

        let result = SubtitleCuePolicy.activeCues(
            in: all,
            at: sourceSeconds,
            maxSpan: maxCueSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        // Publishing the same cues again redraws the overlay for nothing.
        let changed = result.count != subtitleCues.count
            || !zip(result, subtitleCues).allSatisfy { pair in pair.0.id == pair.1.id }
        guard changed else { return }
        subtitleCues = result
    }

    func setPlaying(_ value: Bool) {
        guard isPlaying != value else { return }
        isPlaying = value
        publishTimeline()
    }

    func setBuffering(_ value: Bool) {
        if isBuffering != value { isBuffering = value }
    }

    func handlePhaseChange(_ phase: PlaybackPhase) {
        switch phase {
        case .loading, .rebuffering, .stalled, .seeking:
            setBuffering(true)
        case .playing, .paused, .ended, .error:
            setBuffering(false)
        case .idle:
            break
        }
    }

    func handleStateChange(_ state: PlaybackState) {
        switch state {
        case .playing:
            hasStartedPlayback = true
            let wasPlaying = isPlaying
            setBuffering(false)
            setPlaying(true)
            // So the dashboard flips its play/pause button right away
            if !wasPlaying {
                onProgress?(currentSeconds, false)
            }
            if !didApplyInitialTracks {
                didApplyInitialTracks = true
                if let pendingAudioStream { applyAudio(pendingAudioStream) }
                applySubtitle(pendingSubtitle)
                if hasPendingSecondarySubtitle {
                    applySecondarySubtitle(pendingSecondarySubtitle)
                    hasPendingSecondarySubtitle = false
                }
                pendingAudioStream = nil
                pendingSubtitle = .unchanged
            }
        case .paused:
            setBuffering(false)
            setPlaying(false)
            onProgress?(currentSeconds, true)
        case .loading, .seeking:
            setBuffering(true)
        case .ended:
            setPlaying(false)
            finish()
        case .error(let message):
            setPlaying(false)
            print(
                "Pelagica playback: AetherEngine reported an error for " +
                    "\(loadedURL?.absoluteString ?? "nil"): \(message)"
            )
            onPlaybackFailed?()
        case .idle:
            setPlaying(false)
        }
    }

    func handleTimeChange(_ seconds: TimeInterval) {
        guard seconds.isFinite else { return }
        // While scrubbing the UI owns the position, so a tick must not pull the bar back
        if !isScrubbing {
            currentSeconds = seconds
            updateRemainingSample()
        }
        onTimeTick?(currentSeconds)
        // The first report comes two seconds in, so a short look still reaches the server. After
        // that it is every ten seconds. A pause reports on its own, from the state change.
        let isDue = PlaybackProgressPolicy.isReportDue(
            currentSeconds: currentSeconds,
            lastReported: lastProgressReport
        )
        if isDue {
            lastProgressReport = currentSeconds
            onProgress?(currentSeconds, !isPlaying)
            publishTimeline()
        }
    }

    func finish() {
        guard !didReachEnd else { return }
        didReachEnd = true
        nowPlaying.setIdleTimerDisabled(false)
        onPlaybackEnded?()
    }

    /// Samples the seconds left so the end-time estimate follows the wall clock between ticks.
    func updateRemainingSample(at now: Date = Date()) {
        clock.remainingSeconds = max(0, durationSeconds - currentSeconds)
        clock.remainingSampledAt = now
    }
}
