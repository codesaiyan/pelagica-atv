//
//  PlayerControlsOverlay+Actions.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

extension PlayerControlsOverlay {

    /// Driven from the clock without observing it, so this view only re-renders when a segment
    /// starts or ends rather than on every position update.
    func updateSkipSegment(at now: TimeInterval) {
        let segment: ActiveSkipSegment?
        if let introRange, introRange.contains(now) {
            segment = ActiveSkipSegment(kind: .intro, endSeconds: introRange.upperBound)
        } else if let outroRange, outroRange.contains(now) {
            segment = ActiveSkipSegment(kind: .outro, endSeconds: outroRange.upperBound)
        } else {
            segment = nil
        }
        if segment != activeSkipSegment {
            activeSkipSegment = segment
        }
    }

    // MARK: Header

    var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let subtitle {
                Text(title)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(subtitle)
                    .font(.system(size: 40, weight: .bold))
            } else {
                Text(title)
                    .font(.system(size: 40, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
    }

    // MARK: Transport bar

    var transportBar: some View {
        VStack(alignment: .leading, spacing: 24) {
            Button {
                if controller.isScrubbing {
                    controller.commitScrub()
                } else if controlsVisible {
                    controller.togglePlayPause()
                }
                showControls()
            } label: {
                ScrubberBar(clock: controller.clock, trickplay: trickplay)
                    .opacity(controlsVisible ? 1 : 0)
            }
            .buttonStyle(ScrubberButtonStyle())
            .focused($focusedField, equals: .scrubber)
            .onMoveCommand { direction in
                guard !isSwipeMoveCommand else { return }
                switch direction {
                case .left:
                    controller.scrub(by: -Self.jumpSeconds)
                    scrubGeneration += 1
                case .right:
                    controller.scrub(by: Self.jumpSeconds)
                    scrubGeneration += 1
                default: break
                }
                showControls()
            }

            if controlsVisible {
                trackMenus
                    .transition(.opacity)
            }
        }
    }

    var isSwipeMoveCommand: Bool {
        if isTouchScrubbing { return true }
        guard let touchScrubActivity else { return false }
        return .now - touchScrubActivity < Self.swipeMoveCommandGrace
    }

    func handleTouchScrub(_ event: TouchpadScrubDetector.Event) {
        touchScrubActivity = .now
        switch event {
        case .began:
            isTouchScrubbing = true
        case .scrub(let seconds):
            controller.scrub(by: seconds)
            scrubGeneration += 1
            showControls()
        case .ended:
            isTouchScrubbing = false
        }
    }

    var trackMenus: some View {
        HStack(spacing: 24) {
            if audioStreams.count > 1 {
                Button {
                    togglePanel(.audio)
                } label: {
                    Label(Strings.Player.audiotracks, systemImage: "waveform")
                }
                .focused($focusedField, equals: .audio)
            }

            if !subtitleStreams.isEmpty {
                Button {
                    togglePanel(.subtitles)
                } label: {
                    Label(Strings.Common.subtitles, systemImage: "captions.bubble")
                }
                .focused($focusedField, equals: .subtitles)
            }

            Spacer()

            if playbackInfo != nil {
                Button {
                    showsPlaybackInfo.toggle()
                } label: {
                    Image(systemName: showsPlaybackInfo ? "info.circle.fill" : "info.circle")
                }
                .focused($focusedField, equals: .playbackInfo)
            }
        }
        .font(.system(size: 24, weight: .semibold))
        .focusSection()
    }

    // MARK: Track panel

    /// An in-overlay replacement for `Menu`: a system menu takes focus out of this view tree and
    /// doesn't reliably hand it back, which leaves the remote's commands with nowhere to go.
    func trackPanel(_ panel: TrackPanel) -> some View {
        let options = trackOptions(for: panel)
        let selected = selectedIndex(for: panel)
        return ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(options) { option in
                    Button {
                        select(option, in: panel)
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "checkmark")
                                .opacity(option.streamIndex == selected ? 1 : 0)
                            Text(option.title)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(TrackOptionButtonStyle())
                    .focused($focusedField, equals: .trackOption(option.streamIndex))
                }
            }
            .padding(16)
        }
        .scrollClipDisabled()
        .frame(width: 640)
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if DeviceCapabilities.usesSolidEffects {
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color.black.opacity(0.82))
            } else {
                RoundedRectangle(cornerRadius: 24)
                    .fill(.ultraThinMaterial)
            }
        }
        .clipped()
        .focusSection()
    }

    func trackOptions(for panel: TrackPanel) -> [TrackOption] {
        switch panel {
        case .audio:
            return audioStreams.map { TrackOption(streamIndex: $0.index, title: audioTitle(for: $0)) }
        case .subtitles:
            return [TrackOption(streamIndex: nil, title: Strings.Player.off)]
                + subtitleStreams.map { TrackOption(streamIndex: $0.index, title: subtitleTitle(for: $0)) }
        }
    }

    func selectedIndex(for panel: TrackPanel) -> Int? {
        switch panel {
        case .audio: return selectedAudioIndex
        case .subtitles: return selectedSubtitleIndex
        }
    }

    func togglePanel(_ panel: TrackPanel) {
        if openPanel == panel {
            closePanel(panel)
            return
        }
        openPanel = panel
        let row = initialRow(for: panel)
        // Defer until the panel's rows exist, otherwise the focus request is dropped.
        Task { @MainActor in
            focusedField = .trackOption(row)
        }
    }

    func initialRow(for panel: TrackPanel) -> Int? {
        let options = trackOptions(for: panel)
        let selected = selectedIndex(for: panel)
        return options.contains { $0.streamIndex == selected } ? selected : options.first?.streamIndex
    }

    func closePanel(_ panel: TrackPanel) {
        openPanel = nil
        Task { @MainActor in
            switch panel {
            case .audio: focusedField = .audio
            case .subtitles: focusedField = .subtitles
            }
        }
    }

    func select(_ option: TrackOption, in panel: TrackPanel) {
        switch panel {
        case .audio:
            if let stream = audioStreams.first(where: { $0.index == option.streamIndex }) {
                onSelectAudio(stream)
            }
        case .subtitles:
            onSelectSubtitle(subtitleStreams.first { $0.index == option.streamIndex })
        }
        closePanel(panel)
    }

    func audioTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.audio) \(stream.index ?? 0)"
    }

    func subtitleTitle(for stream: MediaStream) -> String {
        stream.displayTitle ?? stream.language ?? "\(Strings.Item.subtitle) \(stream.index ?? 0)"
    }

    // MARK: Visibility

    func showControls() {
        controlsVisible = true
        scheduleAutoHide()
    }

    func hideControls() {
        controlsVisible = false
        openPanel = nil
        if focusedField != .skip {
            focusedField = .scrubber
        }
    }

    func scheduleAutoHide() {
        hideGeneration += 1
    }
}
