//
//  PlayerControlsOverlay.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

enum SkipSegmentKind {
    case intro
    case outro

    var title: String {
        switch self {
        case .intro: return Strings.Player.skipintro
        case .outro: return Strings.Player.skipoutro
        }
    }
}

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
        case audio
        case subtitles
        case playbackInfo
        case skip
        /// A row in the open track panel, keyed by stream index (`nil` for "Off").
        case trackOption(Int?)
    }

    enum TrackPanel {
        case audio
        case subtitles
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
    @State var holdDirection: MoveCommandDirection?
    @State var showsPlaybackInfo = false
    @State var touchScrubActivity: ContinuousClock.Instant?
    @State var isTouchScrubbing = false

    static let jumpSeconds: TimeInterval = 10
    static let autoHideDelay: Duration = .seconds(5)
    /// How long the scrub position rests before it's committed
    static let scrubCommitDelay: Duration = .seconds(0.8)
    static let holdTickInterval: Duration = .milliseconds(200)
    static let swipeMoveCommandGrace: Duration = .milliseconds(400)

    /// Seconds to move per tick while an arrow is held, speeding up the longer it's held.
    static func holdStep(after held: Duration) -> TimeInterval {
        switch held {
        case ..<Duration.seconds(1.5): return 10
        case ..<Duration.seconds(3.5): return 30
        default: return 60
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0.75), .clear, .clear, .black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .opacity(controlsVisible ? 1 : 0)

            if controller.isBuffering {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.4)
            }

            if !controller.isBuffering && !controller.isPlaying {
                Image(systemName: "pause.fill")
                    .foregroundStyle(.white)
                    .padding(LayoutSpacing.regular)
                    .background(.black.opacity(0.6), in: .circle)
                    .scaleEffect(2)
            }

            if showsPlaybackInfo, let playbackInfo {
                PlaybackInfoPanel(controller: controller, details: playbackInfo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.horizontal, LayoutSpacing.screenEdge)
                    .padding(.vertical, LayoutSpacing.page)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                PlayerControlsHeaderView(title: title, subtitle: subtitle)
                    .opacity(controlsVisible ? 1 : 0)
                Spacer()
                HStack(alignment: .bottom) {
                    if let openPanel, controlsVisible {
                        trackPanel(openPanel)
                            .padding(.bottom, LayoutSpacing.large)
                            .transition(.opacity)
                    }
                    Spacer()
                    if let activeSkipSegment {
                        Button {
                            controller.seek(to: activeSkipSegment.endSeconds)
                        } label: {
                            Label(activeSkipSegment.kind.title, systemImage: "forward.fill")
                        }
                        .focused($focusedField, equals: .skip)
                        .disabled(openPanel != nil)
                        .padding(.bottom, LayoutSpacing.large)
                    }
                }
                PlayerControlsTransportBarView(
                    controller: controller,
                    trickplay: trickplay,
                    controlsVisible: controlsVisible,
                    focusedField: $focusedField,
                    scrubGeneration: $scrubGeneration,
                    isSwipeMoveCommand: { isSwipeMoveCommand },
                    showControls: { showControls() },
                    trackMenus: {
                        PlayerControlsTrackMenusView(
                            audioStreams: audioStreams,
                            subtitleStreams: subtitleStreams,
                            playbackInfo: playbackInfo,
                            focusedField: $focusedField,
                            showsPlaybackInfo: $showsPlaybackInfo,
                            onTogglePanel: { togglePanel($0) }
                        )
                    }
                )
                .disabled(openPanel != nil)
            }
            .padding(.horizontal, LayoutSpacing.screenEdge)
            .padding(.vertical, LayoutSpacing.page)
        }
        .animation(.easeInOut(duration: 0.25), value: controlsVisible)
        .animation(.easeInOut(duration: 0.2), value: openPanel)
        .animation(.easeInOut(duration: 0.2), value: showsPlaybackInfo)
        .onPlayPauseCommand {
            controller.commitScrub()
            controller.togglePlayPause()
            showControls()
        }
        .onExitCommand {
            if controller.isScrubbing {
                controller.cancelScrub()
                showControls()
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
            DirectionalHoldDetector(isEnabled: focusedField == .scrubber) { holdDirection = $0 }
        }
        .background {
            TouchpadScrubDetector(isEnabled: focusedField == .scrubber, onEvent: handleTouchScrub)
        }
        .task(id: holdDirection) {
            guard let holdDirection else { return }
            let sign: TimeInterval = holdDirection == .left ? -1 : 1
            let start = ContinuousClock.now
            while !Task.isCancelled {
                controller.scrub(by: sign * Self.holdStep(after: .now - start))
                scrubGeneration += 1
                showControls()
                try? await Task.sleep(for: Self.holdTickInterval)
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

// MARK: - Scrubber

struct ScrubberBar: View {
    let clock: PlaybackClock
    let trickplay: TrickplayProvider?

    @State private var previewWidth: CGFloat = 0
    @State private var trackWidth: CGFloat = 0

    private static let trackHeight: CGFloat = 10
    private static let headWidth: CGFloat = 6
    private static let headHeight: CGFloat = 30
    private static let previewGap: CGFloat = 28

    /// The scrub target while scrubbing, otherwise the playback position
    private var displayedSeconds: TimeInterval { clock.scrubSeconds ?? clock.currentSeconds }
    private var durationSeconds: TimeInterval { clock.durationSeconds }

    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white.opacity(clock.scrubSeconds == nil ? 1 : 0.5))
                    .frame(width: trackWidth * fraction(of: clock.currentSeconds))
            }
            .frame(height: Self.trackHeight)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
            .overlay(alignment: .leading) {
                if let scrubSeconds = clock.scrubSeconds {
                    Capsule().fill(.white)
                        .frame(width: Self.headWidth, height: Self.headHeight)
                        .offset(x: trackWidth * fraction(of: scrubSeconds) - Self.headWidth / 2)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if let scrubSeconds = clock.scrubSeconds {
                    let center = trackWidth * fraction(of: scrubSeconds)
                    let leading = min(max(0, center - previewWidth / 2), max(0, trackWidth - previewWidth))
                    ScrubPreview(seconds: scrubSeconds, trickplay: trickplay)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { previewWidth = $0 }
                        .offset(x: leading, y: -(Self.trackHeight + Self.previewGap))
                }
            }

            HStack {
                Text(Self.format(displayedSeconds))
                Spacer()
                Text("-" + Self.format(max(0, durationSeconds - displayedSeconds)))
            }
            .font(.timecode)
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    private func fraction(of seconds: TimeInterval) -> CGFloat {
        guard durationSeconds > 0 else { return 0 }
        return CGFloat(min(max(seconds / durationSeconds, 0), 1))
    }

    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let duration = Duration.seconds(total)
        if total >= 3600 {
            return duration.formatted(.time(pattern: .hourMinuteSecond))
        }
        return duration.formatted(.time(pattern: .minuteSecond))
    }
}

private struct ScrubPreview: View {
    let seconds: TimeInterval
    let trickplay: TrickplayProvider?

    @State private var image: CGImage?

    private static let thumbnailWidth: CGFloat = 400

    var body: some View {
        VStack(spacing: LayoutSpacing.medium) {
            if let trickplay {
                ZStack {
                    Color.black
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable().scaledToFill()
                    }
                }
                .frame(
                    width: Self.thumbnailWidth,
                    height: Self.thumbnailWidth * CGFloat(trickplay.thumbnailHeight) / CGFloat(trickplay.thumbnailWidth)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.7), lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: DeviceCapabilities.usesSolidEffects ? 4 : 16)
            }

            Text(ScrubberBar.format(seconds))
                .font(.timecodeLarge)
                .foregroundStyle(.white)
                .padding(.horizontal, LayoutSpacing.regular)
                .padding(.vertical, LayoutSpacing.compact)
                .background(.black.opacity(0.6), in: Capsule())
        }
        .task(id: trickplay?.thumbnailIndex(at: seconds)) {
            guard let trickplay else { return }
            let loaded = await trickplay.thumbnail(at: trickplay.thumbnailIndex(at: seconds))
            if !Task.isCancelled, let loaded { image = loaded }
        }
    }
}

struct TrackOptionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TrackOptionBody(configuration: configuration)
    }

    private struct TrackOptionBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.cardTitle)
                .foregroundStyle(isFocused ? .black : .white)
                .padding(.horizontal, LayoutSpacing.roomy)
                .padding(.vertical, LayoutSpacing.regular)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.white.opacity(isFocused ? 1 : 0))
                )
                .scaleEffect(isFocused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}

struct ScrubberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
    }
}
