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
    let trickplay: TrickplayProvider?
    let controlsVisible: Bool
    let scan: SeekScan?
    let audioStreams: [MediaStream]
    let selectedAudioIndex: Int?
    let subtitleStreams: [MediaStream]
    let selectedSubtitleIndex: Int?
    let supportsSubtitleSearch: Bool
    let hasPlaybackInfo: Bool
    @Binding var showsPlaybackInfo: Bool
    let activeSkipSegment: PlayerControlsOverlay.ActiveSkipSegment?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    var scrubGeneration: Binding<Int>
    let isSwipeMoveCommand: () -> Bool
    let showControls: () -> Void
    let onTogglePanel: (PlayerControlsOverlay.TrackPanel) -> Void
    let onSkipSegment: () -> Void
    let onRestart: () -> Void
    let onScrubberSelect: () -> Void
    let onScanPress: (Int) -> Void

    @State private var burst: PlayerTransportReadout.PressBurst?
    @State private var burstGeneration = 0

    private static let burstWindow: Duration = .seconds(1.2)

    var body: some View {
        let readout = PlayerTransportReadout.readout(
            scan: scan,
            burst: burst,
            jumpSeconds: PlayerControlsOverlay.jumpSeconds
        )
        let showsRestart = PlayerRestartPolicy.isVisible(
            hasStarted: controller.hasStartedPlayback,
            position: controller.clock.scrubSeconds ?? controller.currentSeconds
        )
        VStack(spacing: LayoutSpacing.close) {
            if controlsVisible {
                HStack(alignment: .bottom, spacing: LayoutSpacing.regular) {
                    Spacer(minLength: 0)
                    if showsRestart {
                        PlayerTransportChipView(face: .restart, action: onRestart)
                            .focused(focusedField, equals: .restart)
                    }
                    if let activeSkipSegment {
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
                    if hasPlaybackInfo {
                        PlayerTransportChipView(
                            face: .playbackInfo(isOpen: showsPlaybackInfo),
                            action: { showsPlaybackInfo.toggle() }
                        )
                        .focused(focusedField, equals: .playbackInfo)
                    }
                }
                .transaction { transaction in
                    transaction.animation = .smooth(duration: 0.32)
                }
                .transition(.opacity)
            }
            Button {
                onScrubberSelect()
                showControls()
            } label: {
                ScrubberBar(
                    clock: controller.clock,
                    trickplay: trickplay,
                    isFocused: focusedField.wrappedValue == .scrubber,
                    isPaused: !controller.isPlaying && !controller.isBuffering,
                    readout: readout
                )
                .opacity(controlsVisible ? 1 : 0)
            }
            .buttonStyle(ScrubberButtonStyle())
            .focused(focusedField, equals: .scrubber)
            .onMoveCommand { direction in
                guard !isSwipeMoveCommand() else { return }
                switch direction {
                case .left:
                    if scan != nil {
                        onScanPress(-1)
                    } else {
                        handleMove(.left, seconds: -PlayerControlsOverlay.jumpSeconds)
                    }
                case .right:
                    if scan != nil {
                        onScanPress(1)
                    } else {
                        handleMove(.right, seconds: PlayerControlsOverlay.jumpSeconds)
                    }
                default:
                    break
                }
                showControls()
            }
        }
        .onChange(of: scan != nil) { _, active in
            guard active else { return }
            burst = nil
            burstGeneration += 1
        }
        .task(id: burstGeneration) {
            guard burst != nil else { return }
            try? await Task.sleep(for: Self.burstWindow)
            guard !Task.isCancelled else { return }
            burst = nil
        }
    }

    /// While playing, a press seeks right away. While paused, it moves the scrub position.
    private func handleMove(_ direction: MoveCommandDirection, seconds: TimeInterval) {
        let sign = seconds < 0 ? -1 : 1
        if controller.isPlaying {
            controller.jump(by: seconds)
        } else {
            controller.scrub(by: seconds)
            scrubGeneration.wrappedValue += 1
        }
        burst = (burst ?? PlayerTransportReadout.PressBurst(direction: sign, count: 0))
            .adding(direction: sign)
        burstGeneration += 1
    }
}
