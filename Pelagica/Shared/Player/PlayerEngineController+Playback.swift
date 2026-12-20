//
//  PlayerEngineController+Playback.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import JellyfinAPI
import UIKit

extension PlayerEngineController {

    // MARK: Now Playing

    func setNowPlayingMetadata(title: String, subtitle: String?, overview: String?) {
        nowPlaying.setMetadata(title: title, subtitle: subtitle, overview: overview)
        publishTimeline()
    }

    func setNowPlayingArtwork(_ image: UIImage?) {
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
        let clamped = max(0, durationSeconds > 0 ? min(seconds, durationSeconds - 1) : seconds)
        currentSeconds = clamped
        publishTimeline()
        // A seek reports at once, so the server learns the new position even if the next tick is
        // ten seconds away. One report per second at most, so a held skip key is not a flood.
        if abs(clamped - lastProgressReport) >= 1 {
            lastProgressReport = clamped
            onProgress?(clamped, !isPlaying)
        }
        guard let engine else { return }
        Task { await engine.seek(to: clamped) }
    }

    func jump(by seconds: TimeInterval) {
        seek(to: currentSeconds + seconds)
    }

    // MARK: Scrubbing

    var isScrubbing: Bool { clock.scrubSeconds != nil }

    /// Moves the scrub position without touching playback; call `commitScrub()` to seek there
    func scrub(by seconds: TimeInterval) {
        scrub(to: (clock.scrubSeconds ?? currentSeconds) + seconds)
    }

    /// Moves the scrub position to an absolute time without touching playback; call `commitScrub()` to seek there
    func scrub(to seconds: TimeInterval) {
        let upperBound = durationSeconds > 0 ? durationSeconds - 1 : .greatestFiniteMagnitude
        clock.scrubSeconds = min(max(0, seconds), upperBound)
    }

    func commitScrub() {
        guard let target = clock.scrubSeconds else { return }
        clock.scrubSeconds = nil
        seek(to: target)
    }

    func cancelScrub() {
        clock.scrubSeconds = nil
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
            let track = engine.addExternalSubtitleTrack(ExternalSubtitleTrack(
                url: url,
                name: stream.displayTitle,
                language: stream.language,
                isForced: stream.isForced == true
            ))
            engine.selectSubtitleTrack(index: track.id)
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
        // No `receive(on:)`: the engine and its clock are main-actor, so every publisher below
        // already arrives here. A hop per tick only delays it by a runloop turn.
        engine.$state
            .sink { [weak self] in self?.handleStateChange($0) }
            .store(in: &observers)
        engine.$playbackPhase
            .sink { [weak self] in self?.handlePhaseChange($0) }
            .store(in: &observers)
        engine.clock.$currentTime
            .sink { [weak self] in self?.handleTimeChange($0) }
            .store(in: &observers)
        engine.$duration
            .sink { [weak self] duration in
                guard let self, duration > 0, duration != self.durationSeconds else { return }
                self.durationSeconds = duration
                self.publishTimeline()
            }
            .store(in: &observers)
        engine.clock.$sourceTime
            .sink { [weak self] time in
                guard let self, time != self.sourceSeconds else { return }
                self.sourceSeconds = time
                self.refreshSubtitleCues()
            }
            .store(in: &observers)
        engine.$subtitleCues
            .sink { [weak self] _ in
                // A new track: its longest cue has to be measured again.
                self?.maxCueSpan = 0
                self?.refreshSubtitleCues()
            }
            .store(in: &observers)
    }

    /// Every cue on screen at `sourceSeconds`.
    ///
    /// The clock ticks about ten times a second, so a scan of the whole track here would run at
    /// that rate for every title with subtitles. The cues are sorted by start time, so the first
    /// cue that starts after now is found by binary search and only the cues that can still be on
    /// screen are walked back. The walk is bounded by the longest cue in the track, measured once
    /// per track.
    func refreshSubtitleCues() {
        guard let engine else {
            if !subtitleCues.isEmpty { subtitleCues = [] }
            return
        }
        let all = engine.subtitleCues
        guard !all.isEmpty else {
            if !subtitleCues.isEmpty { subtitleCues = [] }
            return
        }
        if maxCueSpan == 0 {
            maxCueSpan = all.reduce(0) { max($0, $1.endTime - $1.startTime) }
        }

        let time = sourceSeconds
        var low = 0
        var high = all.count
        while low < high {
            let middle = (low + high) / 2
            if all[middle].startTime > time {
                high = middle
            } else {
                low = middle + 1
            }
        }
        var active: [SubtitleCue] = []
        var index = low - 1
        while index >= 0, all[index].startTime >= time - maxCueSpan {
            if all[index].endTime >= time {
                active.append(all[index])
            }
            index -= 1
        }
        let result = Array(active.reversed())
        // Publishing the same cues again redraws the overlay for nothing.
        guard result.map(\.id) != subtitleCues.map(\.id) else { return }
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
        }
        // The first report comes two seconds in, so a short look still reaches the server. After
        // that it is every ten seconds. A pause reports on its own, from the state change.
        let isDue = lastProgressReport == 0
            ? currentSeconds >= 2
            : currentSeconds - lastProgressReport >= 10
        if isDue {
            lastProgressReport = currentSeconds
            onProgress?(currentSeconds, !isPlaying)
            publishTimeline()
        }
    }

    func finish() {
        guard !didReachEnd else { return }
        didReachEnd = true
        UIApplication.shared.isIdleTimerDisabled = false
        onPlaybackEnded?()
    }
}
