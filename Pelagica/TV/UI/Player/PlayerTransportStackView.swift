//
//  PlayerTransportStackView.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import SwiftUI

/// Track panel and transport bar stacked above the bottom edge of the player.
struct PlayerTransportStackView: View {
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
    let openPanel: PlayerControlsOverlay.TrackPanel?
    let trackOptions: [PlayerControlsOverlay.TrackOption]
    let selectedTrackIndex: Int?
    let isDisabled: Bool
    let onSelectTrack: (PlayerControlsOverlay.TrackOption) -> Void
    let onDeleteTrack: (PlayerControlsOverlay.TrackOption) -> Void
    let onTogglePanel: (PlayerControlsOverlay.TrackPanel) -> Void
    let onSkipSegment: () -> Void
    let onRestart: () -> Void
    let onPlayNextEpisode: () -> Void
    let onToggleUpscaling: () -> Void
    let onScrubberSelect: () -> Void
    let onMoveCommand: (MoveCommandDirection) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.none) {
            Spacer(minLength: 0)
            if let openPanel, controlsVisible {
                PlayerTrackPanelContainer(
                    panel: openPanel,
                    options: trackOptions,
                    selected: selectedTrackIndex,
                    focusedField: focusedField,
                    onSelect: onSelectTrack,
                    onDelete: onDeleteTrack
                )
            }
            PlayerControlsTransportBarView(
                controller: controller,
                scrubPreview: scrubPreview,
                controlsVisible: controlsVisible,
                scan: scan,
                pressBurst: pressBurst,
                audioStreams: audioStreams,
                selectedAudioIndex: selectedAudioIndex,
                subtitleStreams: subtitleStreams,
                selectedSubtitleIndex: selectedSubtitleIndex,
                supportsSubtitleSearch: supportsSubtitleSearch,
                hasPlaybackInfo: hasPlaybackInfo,
                showsPlaybackInfo: $showsPlaybackInfo,
                activeSkipSegment: activeSkipSegment,
                nextEpisode: nextEpisode,
                nextEpisodeCountdownProgress: nextEpisodeCountdownProgress,
                upscaleToggleState: upscaleToggleState,
                focusedField: focusedField,
                onTogglePanel: onTogglePanel,
                onSkipSegment: onSkipSegment,
                onRestart: onRestart,
                onPlayNextEpisode: onPlayNextEpisode,
                onToggleUpscaling: onToggleUpscaling,
                onScrubberSelect: onScrubberSelect,
                onMoveCommand: onMoveCommand
            )
            .disabled(isDisabled)
        }
        .padding(.horizontal, LayoutSpacing.screenEdge)
        .padding(.bottom, LayoutSpacing.page)
    }
}
