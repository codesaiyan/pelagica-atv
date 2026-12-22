//
//  PlayerControlsOverlay+TransportInput.swift
//  Pelagica
//

import Foundation
import SwiftUI

/// Select, directional presses, and focus rules for the hidden transport and its floating prompts.
extension PlayerControlsOverlay {

    // MARK: Hidden transport

    /// Whether the skip prompt is shown. The next-episode prompt replaces any skip action when
    /// both are available, so the skip button never appears beside it.
    static func showsSkipSegment(hasActiveSkipSegment: Bool, hasNextEpisode: Bool) -> Bool {
        hasActiveSkipSegment && !hasNextEpisode
    }

    /// What Select does while the transport is hidden. The next-episode prompt plays the next
    /// item when present, then a skip segment wins, then Select toggles playback.
    enum HiddenSelectAction: Equatable {
        case skipSegment
        case playNextEpisode
        case togglePlayback
    }

    static func hiddenSelectAction(hasSkipSegment: Bool, hasNextEpisode: Bool) -> HiddenSelectAction {
        if hasNextEpisode { return .playNextEpisode }
        if hasSkipSegment { return .skipSegment }
        return .togglePlayback
    }

    /// Focus target for the floating prompts while the transport is hidden. The visible prompt is
    /// the default Select target, so the next-episode prompt wins when both exist.
    static func hiddenPromptFocusTarget(hasSkipSegment: Bool, hasNextEpisode: Bool) -> Field? {
        if hasNextEpisode { return .nextEpisode }
        if hasSkipSegment { return .skip }
        return nil
    }

    var hiddenPromptFocus: Field? {
        Self.hiddenPromptFocusTarget(
            hasSkipSegment: activeSkipSegment != nil,
            hasNextEpisode: nextEpisode != nil
        )
    }

    func handleHiddenSelect() {
        switch Self.hiddenSelectAction(
            hasSkipSegment: activeSkipSegment != nil,
            hasNextEpisode: nextEpisode != nil
        ) {
        case .skipSegment:
            skipActiveSegment()
        case .playNextEpisode:
            onPlayNextEpisode()
        case .togglePlayback:
            controller.togglePlayPause()
            showControls()
        }
    }

    /// Keeps the floating prompt focused as soon as it is in the hierarchy. The request is
    /// deferred because a synchronous focus set can be dropped before the pill is inserted.
    func focusHiddenPromptIfNeeded() {
        guard !controlsVisible,
            !subtitleSearchVisible,
            !isSubtitleDeletePromptVisible,
            let target = hiddenPromptFocus
        else { return }
        Task { @MainActor in
            guard !controlsVisible,
                !subtitleSearchVisible,
                !isSubtitleDeletePromptVisible,
                hiddenPromptFocus == target,
                focusedField != target
            else { return }
            focusedField = target
        }
    }

    func handleNextEpisodeChange(_ prompt: NextEpisodePrompt?) {
        if prompt != nil, !controlsVisible {
            focusHiddenPromptIfNeeded()
        } else if prompt != nil, controlsVisible, focusedField == .skip {
            focusPromptAfterLayoutChange(.nextEpisode)
        } else if prompt == nil, focusedField == .nextEpisode {
            if activeSkipSegment != nil {
                if controlsVisible {
                    focusPromptAfterLayoutChange(.skip)
                } else {
                    focusHiddenPromptIfNeeded()
                }
            } else {
                focusedField = .scrubber
            }
        }
    }

    /// Waits for the replaced prompt to enter the hierarchy before moving focus to it.
    private func focusPromptAfterLayoutChange(_ target: Field) {
        Task { @MainActor in
            guard controlsVisible else { return }
            if target == .nextEpisode {
                guard nextEpisode != nil else { return }
            } else {
                guard activeSkipSegment != nil, nextEpisode == nil else { return }
            }
            focusedField = target
        }
    }

    func handleActiveSkipChange(_ kind: SkipSegmentKind?) {
        if kind != nil, !controlsVisible, nextEpisode == nil {
            focusHiddenPromptIfNeeded()
        } else if kind == nil, focusedField == .skip || focusedField == nil {
            if !controlsVisible, nextEpisode != nil {
                focusHiddenPromptIfNeeded()
            } else {
                focusedField = .scrubber
            }
        }
    }

    func handleFocusedFieldChange(_ field: Field?) {
        scheduleAutoHide()
        guard field == nil else { return }
        Task { @MainActor in
            guard focusedField == nil,
                !subtitleSearchVisible,
                !isSubtitleDeletePromptVisible
            else { return }
            if let openPanel {
                focusedField = .trackOption(initialRow(for: openPanel))
            } else if !controlsVisible, hiddenPromptFocus != nil {
                focusHiddenPromptIfNeeded()
            } else {
                focusedField = .scrubber
            }
        }
    }

    func handleScrubberSelect() {
        if scan != nil || controller.isScrubbing {
            finishScan(commit: true)
        } else if !controlsVisible {
            handleHiddenSelect()
        } else if Self.showsSkipSegment(
            hasActiveSkipSegment: activeSkipSegment != nil,
            hasNextEpisode: nextEpisode != nil
        ) {
            skipActiveSegment()
        } else {
            controller.togglePlayPause()
            showControls()
        }
    }

    func handleMoveCommand(_ direction: MoveCommandDirection) {
        guard !isSwipeMoveCommand else { return }
        switch direction {
        case .left:
            if scan != nil {
                handleScanPress(direction: -1)
            } else {
                moveScrubber(seconds: -Self.jumpSeconds)
            }
        case .right:
            if scan != nil {
                handleScanPress(direction: 1)
            } else {
                moveScrubber(seconds: Self.jumpSeconds)
            }
        default:
            guard !controlsVisible else { return }
            showControls()
            focusedField = .scrubber
            return
        }
        showControls()
        focusedField = .scrubber
    }

    /// While playing, a press seeks right away. While paused, it moves the scrub position.
    private func moveScrubber(seconds: TimeInterval) {
        let sign = seconds < 0 ? -1 : 1
        if controller.isPlaying {
            controller.jump(by: seconds)
        } else {
            controller.scrub(by: seconds)
            scrubGeneration += 1
        }
        burst = (burst ?? PlayerTransportReadout.PressBurst(direction: sign, count: 0))
            .adding(direction: sign)
        burstClearTask?.cancel()
        let clock = self.clock
        burstClearTask = Task { @MainActor in
            await Self.runBurstClear(clock: clock, duration: Self.burstWindow) {
                burst = nil
            }
        }
    }
}
