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

    // MARK: Track panel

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
