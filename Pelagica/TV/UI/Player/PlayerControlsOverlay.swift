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
    let introRange: ClosedRange<TimeInterval>?
    let outroRange: ClosedRange<TimeInterval>?
    let trickplay: TrickplayProvider?
    let playbackInfo: PlaybackInfoDetails?
    let onSelectAudio: (MediaStream) -> Void
    let onSelectSubtitle: (MediaStream?) -> Void
    let onClose: () -> Void

    enum Field: Hashable {
        case scrubber
        case restart
        case audio
        case subtitles
        case playbackInfo
        case skip
        /// A row in the open track panel, keyed by stream index (`nil` for "Off").
        case trackOption(Int?)
    }

    struct ChipVisibility: Equatable {
        let restart: Bool
        let skip: Bool
        let audio: Bool
        let subtitles: Bool
        let playbackInfo: Bool
    }

    enum TrackPanel {
        case audio
        case subtitles

        var title: String {
            switch self {
            case .audio: Strings.Player.audiotracks
            case .subtitles: Strings.Common.subtitles
            }
        }
    }

    struct TrackOption: Identifiable {
        let streamIndex: Int?
        let title: String
        var id: Int { streamIndex ?? -1 }
    }

    @FocusState var focusedField: Field?
    @State var controlsVisible = true
    @State var hideGeneration = 0
    @State var activeSkipSegment: ActiveSkipSegment?
    @State var openPanel: TrackPanel?
    @State var scrubGeneration = 0
    @State var scan: SeekScan?
    @State var showsPlaybackInfo = false
    @State var touchScrubActivity: ContinuousClock.Instant?
    @State var isTouchScrubbing = false
    @State var contentSize: CGSize = .zero

    static let jumpSeconds: TimeInterval = 10
    static let autoHideDelay: Duration = .seconds(3)
    /// How long the scrub position rests before it's committed
    static let scrubCommitDelay: Duration = .seconds(0.8)
    static let holdTickInterval: Duration = .milliseconds(80)
    static let swipeMoveCommandGrace: Duration = .milliseconds(400)

    static let controlScrimStops: [Gradient.Stop] = [
        .init(color: .clear, location: 0.00),
        .init(color: .black.opacity(0.45), location: 0.45),
        .init(color: .black.opacity(0.88), location: 1.00)
    ]
    static let titleScrimStops: [Gradient.Stop] = [
        .init(color: .black.opacity(0.75), location: 0.00),
        .init(color: .black.opacity(0.35), location: 0.55),
        .init(color: .clear, location: 1.00)
    ]
    static let controlScrimHeightFraction: CGFloat = 0.34
    static let titleScrimHeightFraction: CGFloat = 0.22

    var body: some View {
        ZStack {
            PlayerControlScrims(size: contentSize, visible: controlsVisible)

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

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                Spacer(minLength: 0)
                if let openPanel, controlsVisible {
                    HStack(spacing: LayoutSpacing.none) {
                        Spacer(minLength: 0)
                        PlayerTrackPanelView(
                            title: openPanel.title,
                            options: trackOptions(for: openPanel),
                            selected: selectedIndex(for: openPanel),
                            focusedField: $focusedField,
                            onSelect: { select($0, in: openPanel) }
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)))
                    }
                    .padding(.bottom, LayoutSpacing.section)
                }
                PlayerControlsTransportBarView(
                    controller: controller,
                    trickplay: trickplay,
                    controlsVisible: controlsVisible,
                    scan: scan,
                    audioStreams: audioStreams,
                    selectedAudioIndex: selectedAudioIndex,
                    subtitleStreams: subtitleStreams,
                    selectedSubtitleIndex: selectedSubtitleIndex,
                    hasPlaybackInfo: playbackInfo != nil,
                    showsPlaybackInfo: $showsPlaybackInfo,
                    activeSkipSegment: activeSkipSegment,
                    focusedField: $focusedField,
                    scrubGeneration: $scrubGeneration,
                    isSwipeMoveCommand: { isSwipeMoveCommand },
                    showControls: { showControls() },
                    onTogglePanel: { togglePanel($0) },
                    onSkipSegment: { skipActiveSegment() },
                    onRestart: { restartPlayback() },
                    onScrubberSelect: { handleScrubberSelect() },
                    onScanPress: { handleScanPress(direction: $0) }
                )
                .disabled(openPanel != nil)
            }
            .padding(.horizontal, LayoutSpacing.screenEdge)
            .padding(.bottom, LayoutSpacing.page)

            if let activeSkipSegment, !controlsVisible {
                VStack(spacing: LayoutSpacing.none) {
                    Spacer(minLength: 0)
                    HStack(spacing: LayoutSpacing.none) {
                        Spacer(minLength: 0)
                        Button {
                            skipActiveSegment()
                        } label: {
                            PlayerSkipHintView(title: activeSkipSegment.kind.title)
                        }
                        .buttonStyle(PlainActionButtonStyle())
                        .focusEffectDisabled()
                        .focused($focusedField, equals: .skip)
                    }
                    .padding(.bottom, LayoutSpacing.page)
                }
                .padding(.horizontal, LayoutSpacing.screenEdge)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            contentSize = newSize
        }
        .animation(.easeInOut(duration: 0.3), value: controlsVisible)
        .animation(.easeInOut(duration: 0.2), value: openPanel)
        .animation(.easeInOut(duration: 0.2), value: showsPlaybackInfo)
        .animation(.easeInOut(duration: 0.25), value: activeSkipSegment)
        .onPlayPauseCommand {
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
            } else if let openPanel {
                closePanel(openPanel)
            } else if controlsVisible {
                hideControls()
            } else {
                onClose()
            }
        }
        .onAppear {
            focusedField = .scrubber
            scheduleAutoHide()
        }
        .onChange(of: activeSkipSegment?.kind) { _, kind in
            if kind != nil {
                focusedField = .skip
            } else if focusedField == .skip || focusedField == nil {
                focusedField = .scrubber
            }
        }
        .onChange(of: controller.clock.currentSeconds, initial: true) { _, now in updateSkipSegment(at: now) }
        .onChange(of: focusedField) { _, field in
            scheduleAutoHide()
            if field == nil {
                Task { @MainActor in
                    guard focusedField == nil else { return }
                    if let openPanel {
                        focusedField = .trackOption(initialRow(for: openPanel))
                    } else {
                        focusedField = .scrubber
                    }
                }
            }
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

    struct ActiveSkipSegment: Equatable {
        let kind: SkipSegmentKind
        let endSeconds: TimeInterval
    }
}
