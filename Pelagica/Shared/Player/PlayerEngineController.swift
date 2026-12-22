//
//  PlayerEngineController.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import JellyfinAPI
import Observation

/// Drives playback through AetherEngine and publishes the small surface the TV player UI needs.
@MainActor
@Observable
final class PlayerEngineController {
    let clock = PlaybackClock()
    var isPlaying = false
    var isBuffering = true
    /// Cues of the selected subtitle track that are on screen for the current frame.
    var subtitleCues: [SubtitleCue] = []
    /// Longest cue in the current track, so a cue lookup never walks the whole track.
    var maxCueSpan: TimeInterval = 0
    /// Cues of the selected secondary subtitle track that are on screen.
    var secondarySubtitleCues: [SubtitleCue] = []
    var secondaryMaxCueSpan: TimeInterval = 0
    var isLoadingSecondarySubtitles = false
    var isSecondarySubtitleActive = false
    var allSubtitleCues: [SubtitleCue] = []
    var allSecondarySubtitleCues: [SubtitleCue] = []
    /// Engine track ids for sidecar files already registered in this session.
    var externalSubtitleTrackIDs: [URL: Int] = [:]

    var onProgress: ((TimeInterval, Bool) -> Void)?
    /// Every engine clock tick while an item is loaded, for prompt and warm checks.
    var onTimeTick: ((TimeInterval) -> Void)?
    var onPlaybackEnded: (() -> Void)?
    var onPlaybackFailed: (() -> Void)?
    var onRestart: (() -> Void)?
    /// The scrub position, or nil when the scrub ends.
    var onScrubPreviewPosition: ((TimeInterval?) -> Void)?
    /// True once playback reached the playing state for the loaded item.
    var hasStartedPlayback = false

    /// Nil when the engine could not start. `load` then reports a failure.
    let engine: AetherEngine?

    var currentSeconds: TimeInterval {
        get { clock.currentSeconds }
        set { if clock.currentSeconds != newValue { clock.currentSeconds = newValue } }
    }

    var durationSeconds: TimeInterval {
        get { clock.durationSeconds }
        set { if clock.durationSeconds != newValue { clock.durationSeconds = newValue } }
    }

    enum SubtitleSelection {
        case unchanged
        case off
        case embedded(MediaStream)
        case external(MediaStream, URL)
    }

    enum SecondarySubtitleSelection {
        case off
        case embedded(MediaStream)
        case external(MediaStream, URL)
    }

    /// A point-in-time view of the engine, for the playback info panel.
    struct Diagnostics {
        let date: Date
        let state: String
        let phase: String
        let route: String
        let format: String
        let bufferedSeconds: TimeInterval
        let audioDecoder: String?
        let streamURL: URL?
    }

    let nowPlaying = NowPlayingPublisher()
    var observers = Set<AnyCancellable>()
    var embeddedAudioStreams: [MediaStream] = []
    var embeddedSubtitleStreams: [MediaStream] = []
    var pendingAudioStream: MediaStream?
    var pendingSubtitle: SubtitleSelection = .unchanged
    var pendingSecondarySubtitle: SecondarySubtitleSelection = .off
    var hasPendingSecondarySubtitle = false
    var didApplyInitialTracks = false
    var didReachEnd = false
    /// 0 means no report yet, so the first one is the two-second one.
    var lastProgressReport: TimeInterval = 0
    /// Bumped on every `load`/`stop` so a late engine callback doesn't act on the previous item
    var loadGeneration = 0
    var loadedURL: URL?
    var sourceSeconds: TimeInterval = 0
    /// The engine's active upscale stage, mirrored for the chip and the info panel.
    var upscaleStatus: UpscaleStatus?

    init() {
        let engine = try? AetherEngine()
        // No AVPlayerViewController here, so the engine activates the audio session itself.
        engine?.nativeAudioSessionActivationEnabled = true
        self.engine = engine
        observeEngine()
    }

    // MARK: Loading

    func load(
        url: URL,
        startSeconds: TimeInterval,
        knownDurationSeconds: TimeInterval?,
        tracks: PlayerLoadTracks,
        upscaleOptions: PlayerUpscaleOptions,
        /// False for a transcode: the engine's probe cap starves some server remuxes.
        capsProbe: Bool = true
    ) {
        resetForLoad(startSeconds: startSeconds, knownDurationSeconds: knownDurationSeconds, tracks: tracks)
        loadedURL = url

        loadGeneration += 1
        let generation = loadGeneration
        nowPlaying.setIdleTimerDisabled(true)
        activateNowPlaying()
        publishTimeline()

        guard let engine else {
            print("Pelagica playback: AetherEngine could not start")
            onPlaybackFailed?()
            return
        }
        Task { [weak self] in
            do {
                try await engine.load(
                    url: url,
                    startPosition: startSeconds,
                    options: LoadOptions(
                        forceDolbyVisionOnNonDVDisplay: upscaleOptions.forceDolbyVisionOnNonDVDisplay,
                        preferHDR10PlusOverForcedDolbyVision: upscaleOptions.preferHDR10PlusOverForcedDolbyVision,
                        upscalesLowResolutionVideo: upscaleOptions.upscalesLowResolutionVideo,
                        upscaleScaler: upscaleOptions.upscaleScaler,
                        upscalesFullHDVideo: upscaleOptions.upscalesFullHDVideo,
                        ewaLanczos: upscaleOptions.ewaLanczos,
                        lineArt: upscaleOptions.lineArt,
                        matchContentEnabled: true,
                        // A remote file with a heavy tail (cover art, sparse subtitles) otherwise
                        // holds the first frame back to the 50 MB / 60 s defaults.
                        probesize: capsProbe ? 16 * 1024 * 1024 : nil,
                        maxAnalyzeDuration: capsProbe ? 10_000_000 : nil,
                        // The engine picks this track in its one probe, so no switch follows.
                        preferredAudioLanguages: tracks.audioStream?.language.map { [$0] } ?? [],
                        // About one minute of read-ahead (15 segments of ~4 s).
                        forwardBufferSegments: 15,
                        // Leaving the player keeps what this session fetched, so Resume plays
                        // from disk instead of asking the server again.
                        retainsSessionCacheAfterStop: true,
                        deinterlaceDecomb: upscaleOptions.deinterlaceDecomb
                    ),
                    audioSourceStreamIndex: tracks.audioStream?.index.map(Int32.init)
                )
                guard let self, self.loadGeneration == generation else { return }
                engine.play()
            } catch is CancellationError {
                // A newer load or a stop replaced this one.
            } catch {
                guard let self, self.loadGeneration == generation else { return }
                print("Pelagica playback: AetherEngine load failed for \(url.absoluteString): \(error)")
                self.onPlaybackFailed?()
            }
        }
    }

    func stop() {
        loadGeneration += 1
        externalSubtitleTrackIDs = [:]
        upscaleStatus = nil
        engine?.stop()
        nowPlaying.deactivate()
        nowPlaying.setIdleTimerDisabled(false)
        publishTimeline()
    }

}
