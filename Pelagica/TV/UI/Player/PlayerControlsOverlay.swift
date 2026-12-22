//
//  PlayerControlsOverlay.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Sodalite-style player chrome over the video: scrims, title, transport, track menu and skip hint.
struct PlayerControlsOverlay: View {
    let controller: PlayerEngineController

    let title: String
    let subtitle: String?
    let overview: String?
    let audioStreams: [MediaStream]
    let selectedAudioIndex: Int?
    let subtitleStreams: [MediaStream]
    let selectedSubtitleIndex: Int?
    let supportsSubtitleSearch: Bool
    let secondarySubtitleCandidates: [MediaStream]
    let selectedSecondarySubtitleIndex: Int?
    let subtitleSearchVisible: Bool
    let subtitleSearchState: PlaybackSession.SubtitleSearchState
    let subtitleSearchLanguage: String
    let subtitleDeleteState: PlaybackSession.SubtitleDeleteState
    let introRange: ClosedRange<TimeInterval>?
    let outroRange: ClosedRange<TimeInterval>?
    var recapRange: ClosedRange<TimeInterval>?
    var commercialRanges: [ClosedRange<TimeInterval>] = []
    let scrubPreview: ScrubPreviewProvider
    let playbackInfo: PlaybackInfoDetails?
    let nextEpisode: NextEpisodePrompt?
    let nextEpisodeCountdownProgress: Double?
    let upscaleToggleState: PlayerUpscaleOptions.ToggleState?
    let onToggleUpscaling: () -> Void
    let onSelectAudio: (MediaStream) -> Void
    let onSelectSubtitle: (MediaStream?) -> Void
    let onSelectSecondarySubtitle: (MediaStream?) -> Void
    let onPresentSubtitleSearch: () -> Void
    let onDismissSubtitleSearch: () -> Void
    let onSelectSubtitleSearchLanguage: (String) -> Void
    let onDownloadRemoteSubtitle: (RemoteSubtitleInfo) -> Void
    let onRetrySubtitleDownload: () -> Void
    let onRequestSubtitleDelete: (Int) -> Void
    let onConfirmSubtitleDelete: () -> Void
    let onDismissSubtitleDelete: () -> Void
    let onPlayNextEpisode: () -> Void
    let onCancelNextEpisode: () -> Void
    let onClose: () -> Void

    @FocusState var focusedField: Field?
    @State var controlsVisible = false
    @State var hideGeneration = 0
    @State var activeSkipSegment: ActiveSkipSegment?
    @State var openPanel: TrackPanel?
    @State var scrubGeneration = 0
    @State var burst: PlayerTransportReadout.PressBurst?
    @State var burstClearTask: Task<Void, Never>?
    @State var scan: SeekScan?
    @State var showsPlaybackInfo = false
    @State var touchScrubActivity: ContinuousClock.Instant?
    @State var isTouchScrubbing = false

    var body: some View {
        let optionsForPanel = openPanel.map { trackOptions(for: $0) } ?? []
        let selectedTrackIndex = openPanel.flatMap { selectedIndex(for: $0) }
        ZStack {
            PlayerControlScrims(visible: controlsVisible)

            if controller.isBuffering {
                PlayerBufferingIndicator()
            }

            if showsPlaybackInfo, let playbackInfo {
                PlaybackInfoPanel(controller: controller, details: playbackInfo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.horizontal, LayoutSpacing.xLarge)
                    .padding(.vertical, LayoutSpacing.xLarge)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            PlayerControlsTopBar(title: title, subtitle: subtitle, visible: controlsVisible)

            PlayerTransportStackView(
                controller: controller,
                scrubPreview: scrubPreview,
                controlsVisible: controlsVisible,
                scan: scan,
                pressBurst: burst,
                audioStreams: audioStreams,
                selectedAudioIndex: selectedAudioIndex,
                subtitleStreams: subtitleStreams,
                selectedSubtitleIndex: selectedSubtitleIndex,
                supportsSubtitleSearch: supportsSubtitleSearch,
                hasPlaybackInfo: playbackInfo != nil,
                showsPlaybackInfo: $showsPlaybackInfo,
                activeSkipSegment: activeSkipSegment,
                nextEpisode: nextEpisode,
                nextEpisodeCountdownProgress: nextEpisodeCountdownProgress,
                upscaleToggleState: upscaleToggleState,
                focusedField: $focusedField,
                openPanel: openPanel,
                trackOptions: optionsForPanel,
                selectedTrackIndex: selectedTrackIndex,
                isDisabled: openPanel != nil || subtitleSearchVisible || isSubtitleDeletePromptVisible,
                onSelectTrack: { (option: PlayerControlsOverlay.TrackOption) in
                    guard let openPanel else { return }
                    select(option, in: openPanel)
                },
                onDeleteTrack: { (option: PlayerControlsOverlay.TrackOption) in
                    requestSubtitleDeletion(option)
                },
                onTogglePanel: { (panel: PlayerControlsOverlay.TrackPanel) in
                    togglePanel(panel)
                },
                onSkipSegment: { skipActiveSegment() },
                onRestart: { restartPlayback() },
                onPlayNextEpisode: onPlayNextEpisode,
                onToggleUpscaling: onToggleUpscaling,
                onScrubberSelect: { handleScrubberSelect() },
                onMoveCommand: { (direction: MoveCommandDirection) in
                    handleMoveCommand(direction)
                }
            )

            PlayerFloatingPillsView(
                activeSkipSegment: activeSkipSegment,
                nextEpisode: nextEpisode,
                nextEpisodeCountdownProgress: nextEpisodeCountdownProgress,
                visible: !controlsVisible && !subtitleSearchVisible && !isSubtitleDeletePromptVisible,
                focusedField: $focusedField,
                onSelect: { handleHiddenSelect() },
                onMoveCommand: { (direction: MoveCommandDirection) in
                    handleMoveCommand(direction)
                }
            )

            PlayerSubtitleDialogsView(
                searchVisible: subtitleSearchVisible,
                searchState: subtitleSearchState,
                searchLanguage: subtitleSearchLanguage,
                deleteState: subtitleDeleteState,
                focusedField: $focusedField,
                onSelectLanguage: onSelectSubtitleSearchLanguage,
                onDownload: onDownloadRemoteSubtitle,
                onRetry: onRetrySubtitleDownload,
                onCancelDelete: onDismissSubtitleDelete,
                onConfirmDelete: onConfirmSubtitleDelete,
                onDismissError: onDismissSubtitleDelete
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.3), value: controlsVisible)
        .animation(.smooth(duration: 0.32), value: openPanel)
        .animation(.easeInOut(duration: 0.2), value: showsPlaybackInfo)
        .animation(.easeInOut(duration: 0.25), value: activeSkipSegment)
        .animation(.easeInOut(duration: 0.3), value: nextEpisode)
        .animation(.easeInOut(duration: 0.3), value: subtitleSearchVisible)
        .animation(.easeInOut(duration: 0.25), value: isSubtitleDeletePromptVisible)
        .onPlayPauseCommand {
            // The search and delete overlays capture remote input.
            guard !subtitleSearchVisible, !isSubtitleDeletePromptVisible else { return }
            if scan != nil || controller.isScrubbing {
                finishScan(commit: true)
            } else {
                controller.togglePlayPause()
                showControls()
            }
        }
        .onExitCommand {
            if scan != nil || controller.isScrubbing {
                finishScan(commit: false)
            } else if isSubtitleDeletePromptVisible {
                onDismissSubtitleDelete()
            } else if subtitleSearchVisible {
                onDismissSubtitleSearch()
            } else if let openPanel {
                closePanel(openPanel)
            } else if controlsVisible {
                hideControls()
            } else if nextEpisode != nil {
                onCancelNextEpisode()
            } else {
                onClose()
            }
        }
        .onAppear {
            focusedField = .scrubber
            scheduleAutoHide()
        }
        .onChange(of: activeSkipSegment?.kind) { _, kind in handleActiveSkipChange(kind) }
        .onChange(of: nextEpisode) { _, prompt in handleNextEpisodeChange(prompt) }
        .onChange(of: controlsVisible) { _, visible in handleControlsVisibilityChange(visible) }
        .onChange(of: controller.clock.currentSeconds, initial: true) { _, now in updateSkipSegment(at: now) }
        .onChange(of: skipSegmentRanges) { _, _ in updateSkipSegment(at: controller.clock.currentSeconds) }
        .onChange(of: focusedField) { _, field in handleFocusedFieldChange(field) }
        .onChange(of: subtitleSearchVisible) { _, visible in
            handleSubtitleSearchVisibilityChange(visible)
        }
        .onChange(of: subtitleDeleteState) { _, state in
            handleSubtitleDeleteStateChange(state)
        }
        .onChange(of: controller.isPlaying) { _, _ in scheduleAutoHide() }
        .task(id: hideGeneration) {
            try? await Task.sleep(for: Self.autoHideDelay)
            guard !Task.isCancelled,
                controller.isPlaying,
                focusedField == .scrubber,
                !controller.isScrubbing
            else { return }
            controlsVisible = false
        }
        .background {
            DirectionalHoldDetector(isEnabled: focusedField == .scrubber) { direction in
                handleHoldDirection(direction)
            }
        }
        .background {
            TouchpadScrubDetector(isEnabled: focusedField == .scrubber, onEvent: handleTouchScrub)
        }
        .task(id: scan != nil) {
            guard scan != nil else { return }
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.holdTickInterval)
                guard !Task.isCancelled, var current = scan else { return }
                let now = clock.now
                current.tick(at: now)
                scan = current
                let delta = Self.seconds(in: last.duration(to: now))
                last = now
                controller.scrub(by: current.movement(elapsed: delta))
                showControls()
            }
        }
        .task(id: scrubGeneration) {
            guard controller.isScrubbing else { return }
            try? await Task.sleep(for: Self.scrubCommitDelay)
            guard !Task.isCancelled else { return }
            controller.commitScrub()
        }
    }
}
