//
//  PlayerControlsTransportBarView.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import SwiftUI

/// Sodalite-style transport: a trailing row of chips, then the timeline and the time row.
struct PlayerControlsTransportBarView: View {
    let controller: PlayerEngineController
    let scrubPreview: ScrubPreviewProvider
    let controlsVisible: Bool
    let scan: SeekScan?
    let pressBurst: PlayerTransportReadout.PressBurst?
    let audioStreams: [MediaStream]
    let selectedAudioIndex: Int?
    let subtitleStreams: [MediaStream]
    let selectedSubtitleIndex: Int?
    let supportsSubtitleSearch: Bool
    let hasPlaybackInfo: Bool
    @Binding var showsPlaybackInfo: Bool
    let activeSkipSegment: PlayerControlsOverlay.ActiveSkipSegment?
    let nextEpisode: NextEpisodePrompt?
    let nextEpisodeCountdownProgress: Double?
    let upscaleToggleState: PlayerUpscaleOptions.ToggleState?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onTogglePanel: (PlayerControlsOverlay.TrackPanel) -> Void
    let onSkipSegment: () -> Void
    let onRestart: () -> Void
    let onPlayNextEpisode: () -> Void
    let onToggleUpscaling: () -> Void
    let onScrubberSelect: () -> Void
    let onMoveCommand: (MoveCommandDirection) -> Void

    var body: some View {
        let readout = PlayerTransportReadout.readout(
            scan: scan,
            burst: pressBurst,
            jumpSeconds: PlayerControlsOverlay.jumpSeconds
        )
        let showsRestart = PlayerRestartPolicy.isVisible(
            hasStarted: controller.hasStartedPlayback,
            position: controller.clock.scrubSeconds ?? controller.currentSeconds
        )
        VStack(spacing: LayoutSpacing.close) {
            if controlsVisible, let scrubSeconds = controller.clock.scrubSeconds {
                PlayerScrubPreviewArea(
                    seconds: scrubSeconds,
                    preview: scrubPreview,
                    progress: ScrubberBar.fraction(
                        of: scrubSeconds,
                        duration: controller.clock.durationSeconds
                    )
                )
            }
            if controlsVisible {
                HStack(alignment: .bottom, spacing: LayoutSpacing.regular) {
                    Spacer(minLength: 0)
                    if showsRestart {
                        PlayerTransportChipView(face: .restart, action: onRestart)
                            .focused(focusedField, equals: .restart)
                    }
                    if let activeSkipSegment, nextEpisode == nil {
                        PlayerTransportChipView(
                            face: PlayerChipFace(
                                label: activeSkipSegment.kind.title,
                                icon: PlayerChipFace.skipSegmentIcon
                            ),
                            alwaysShowsLabel: true,
                            action: onSkipSegment
                        )
                        .focused(focusedField, equals: .skip)
                    }
                    if let nextEpisode {
                        PlayerTransportChipView(
                            face: PlayerChipFace(
                                label: nextEpisode.label,
                                icon: PlayerChipFace.nextEpisodeIcon
                            ),
                            alwaysShowsLabel: true,
                            countdownProgress: nextEpisodeCountdownProgress,
                            action: onPlayNextEpisode
                        )
                        .focused(focusedField, equals: .nextEpisode)
                    }
                    if audioStreams.count > 1 {
                        PlayerTransportChipView(
                            face: .audio(trackName: audioStreams
                                .first { $0.index == selectedAudioIndex }
                                .flatMap(PlayerTrackLabels.shortTitle)),
                            action: { onTogglePanel(.audio) }
                        )
                        .focused(focusedField, equals: .audio)
                    }
                    if supportsSubtitleSearch || !subtitleStreams.isEmpty {
                        PlayerTransportChipView(
                            face: .subtitles(trackName: subtitleStreams
                                .first { $0.index == selectedSubtitleIndex }
                                .flatMap(PlayerTrackLabels.shortTitle)),
                            action: { onTogglePanel(.subtitles) }
                        )
                        .focused(focusedField, equals: .subtitles)
                    }
                    if let upscaleToggleState {
                        PlayerTransportChipView(
                            face: .upscaling(upscaleToggleState),
                            action: onToggleUpscaling
                        )
                        .focused(focusedField, equals: .upscaling)
                    }
                    if hasPlaybackInfo {
                        PlayerTransportChipView(
                            face: .playbackInfo(isOpen: showsPlaybackInfo),
                            action: { showsPlaybackInfo.toggle() }
                        )
                        .focused(focusedField, equals: .playbackInfo)
                    }
                }
                .padding(.bottom, LayoutSpacing.tight)
                .transaction { transaction in
                    transaction.animation = .smooth(duration: 0.32)
                }
                .transition(.opacity)
            }
            Button {
                onScrubberSelect()
            } label: {
                ScrubberBar(
                    clock: controller.clock,
                    isFocused: focusedField.wrappedValue == .scrubber,
                    isPaused: !controller.isPlaying && !controller.isBuffering,
                    readout: readout
                )
                .opacity(controlsVisible ? 1 : 0)
            }
            .buttonStyle(ScrubberButtonStyle())
            .focused(focusedField, equals: .scrubber)
            .onMoveCommand { direction in
                onMoveCommand(direction)
            }
        }
    }
}
