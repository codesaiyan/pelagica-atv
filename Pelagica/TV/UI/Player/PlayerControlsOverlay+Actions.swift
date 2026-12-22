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
        let segment = SkipSegmentResolver.active(
            recap: recapRange,
            intro: introRange,
            commercials: commercialRanges,
            time: now
        )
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
        // A swipe takes over the scrub position and cancels any scan without resetting it.
        scan = nil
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

    func skipActiveSegment() {
        guard let activeSkipSegment else { return }
        self.activeSkipSegment = nil
        controller.seek(to: activeSkipSegment.endSeconds)
    }

    func restartPlayback() {
        scan = nil
        controller.restart()
        showControls()
    }

    // MARK: Focus order

    /// Visible transport chips, left to right, with Restart first.
    static func chipFields(_ visibility: ChipVisibility) -> [Field] {
        var fields: [Field] = []
        if visibility.restart { fields.append(.restart) }
        if visibility.skip { fields.append(.skip) }
        if visibility.nextEpisode { fields.append(.nextEpisode) }
        if visibility.audio { fields.append(.audio) }
        if visibility.subtitles { fields.append(.subtitles) }
        if visibility.upscaling { fields.append(.upscaling) }
        if visibility.playbackInfo { fields.append(.playbackInfo) }
        return fields
    }

    /// Keeps a still-visible focus target, otherwise falls back to the scrubber.
    static func focusFallback(preferred: Field?, visibility: ChipVisibility) -> Field {
        if let preferred, preferred == .scrubber || chipFields(visibility).contains(preferred) {
            return preferred
        }
        return .scrubber
    }

    // MARK: Seek scan

    func handleHoldDirection(_ direction: MoveCommandDirection?) {
        let now = ContinuousClock.now
        guard let direction else {
            scan?.release(at: now)
            return
        }
        let sign = direction == .left ? -1 : 1
        if var current = scan {
            current.hold(direction: sign, at: now)
            scan = current
        } else {
            burstClearTask?.cancel()
            burst = nil
            scan = SeekScan(duration: controller.durationSeconds, direction: sign, heldAt: now)
            controller.scrub(by: 0)
        }
        showControls()
    }

    func handleScanPress(direction: Int) {
        guard var current = scan, !current.isHeld else { return }
        current.press(direction: direction, at: .now)
        scan = current
        showControls()
    }

    func finishScan(commit: Bool) {
        scan = nil
        if commit {
            controller.commitScrub()
        } else {
            controller.cancelScrub()
        }
        showControls()
    }

    static func seconds(in duration: Duration) -> TimeInterval {
        let components = duration.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }

    // MARK: Track panel
    func trackOptions(for panel: TrackPanel) -> [TrackOption] {
        switch panel {
        case .audio:
            return audioStreams.map {
                TrackOption(streamIndex: $0.index, title: PlayerTrackLabels.audioTitle(for: $0))
            }
        case .subtitles:
            var options: [TrackOption] = []
            if showsSecondaryHeader {
                options.append(TrackOption(
                    kind: .secondaryHeader,
                    title: secondaryMenuLabel,
                    isPinnedHeader: true,
                    separatorBelow: true
                ))
            }
            options.append(TrackOption(streamIndex: nil, title: Strings.Player.off))
            options += subtitleStreams.map { stream in
                let isExternal = stream.isExternal == true
                return TrackOption(
                    kind: .track(stream.index),
                    title: PlayerTrackLabels.subtitleTitle(for: stream),
                    hint: isExternal ? Strings.Player.subtitleDeleteHint : nil,
                    isExternal: isExternal
                )
            }
            if supportsSubtitleSearch {
                options.append(TrackOption(
                    kind: .searchOnline,
                    title: Strings.Player.subtitleSearchOnline,
                    isPinnedFooter: true,
                    separatorAbove: true
                ))
            }
            return options
        case .secondarySubtitles:
            return [TrackOption(
                kind: .back,
                title: Strings.Common.back,
                isPinnedHeader: true,
                separatorBelow: true
            )]
                + [TrackOption(streamIndex: nil, title: Strings.Player.off)]
                + secondarySubtitleCandidates.map {
                    TrackOption(streamIndex: $0.index, title: PlayerTrackLabels.subtitleTitle(for: $0))
                }
        }
    }

    var showsSecondaryHeader: Bool {
        !secondarySubtitleCandidates.isEmpty || selectedSecondarySubtitleIndex != nil
    }

    var secondaryMenuLabel: String {
        guard
            let selectedSecondarySubtitleIndex,
            let stream = subtitleStreams.first(where: { $0.index == selectedSecondarySubtitleIndex })
        else { return Strings.Player.secondaryOff }
        return Strings.Player.chipSecondary(PlayerTrackLabels.subtitleTitle(for: stream))
    }

    func selectedIndex(for panel: TrackPanel) -> Int? {
        switch panel {
        case .audio: return selectedAudioIndex
        case .subtitles: return selectedSubtitleIndex
        case .secondarySubtitles: return selectedSecondarySubtitleIndex
        }
    }

    func togglePanel(_ panel: TrackPanel) {
        if openPanel == panel {
            closePanel(panel)
            return
        }
        openPanel = panel
        let options = trackOptions(for: panel)
        panelOptions = options
        let row = initialRow(for: panel, options: options)
        // Defer until the panel's rows exist, otherwise the focus request is dropped.
        Task { @MainActor in
            focusedField = .trackOption(row)
        }
    }

    func initialRow(for panel: TrackPanel) -> Int? {
        initialRow(for: panel, options: trackOptions(for: panel))
    }

    private func initialRow(for panel: TrackPanel, options: [TrackOption]) -> Int? {
        let selected = selectedIndex(for: panel)
        if options.contains(where: { $0.kind == .track(selected) }) { return selected }
        if panel == .audio { return options.first?.streamIndex }
        return nil
    }

    func closePanel(_ panel: TrackPanel) {
        openPanel = nil
        panelOptions = []
        let preferred: Field = panel == .audio ? .audio : .subtitles
        let fallback = Self.focusFallback(preferred: preferred, visibility: chipVisibility())
        Task { @MainActor in
            focusedField = fallback
        }
    }

    func chipVisibility() -> ChipVisibility {
        let position = controller.clock.scrubSeconds ?? controller.currentSeconds
        return ChipVisibility(
            restart: PlayerRestartPolicy.isVisible(
                hasStarted: controller.hasStartedPlayback,
                position: position
            ),
            skip: Self.showsSkipSegment(
                hasActiveSkipSegment: activeSkipSegment != nil,
                hasNextEpisode: nextEpisode != nil
            ),
            nextEpisode: nextEpisode != nil,
            audio: audioStreams.count > 1,
            subtitles: supportsSubtitleSearch || !subtitleStreams.isEmpty,
            upscaling: upscaleToggleState != nil,
            playbackInfo: playbackInfo != nil
        )
    }

    func select(_ option: TrackOption, in panel: TrackPanel) {
        switch panel {
        case .audio:
            if let stream = audioStreams.first(where: { $0.index == option.streamIndex }) {
                onSelectAudio(stream)
            }
            closePanel(panel)
        case .subtitles:
            selectSubtitleOption(option, in: panel)
        case .secondarySubtitles:
            selectSecondaryOption(option, in: panel)
        }
    }

    private func selectSubtitleOption(_ option: TrackOption, in panel: TrackPanel) {
        switch option.kind {
        case .secondaryHeader:
            openSecondaryPanel()
        case .searchOnline:
            // The search overlay takes focus itself; don't send focus back to the chip first.
            openPanel = nil
            panelOptions = []
            onPresentSubtitleSearch()
        case .track:
            onSelectSubtitle(subtitleStreams.first { $0.index == option.streamIndex })
            closePanel(panel)
        case .back:
            break
        }
    }

    private func selectSecondaryOption(_ option: TrackOption, in panel: TrackPanel) {
        switch option.kind {
        case .back:
            returnToSubtitlePanel()
        case .track:
            onSelectSecondarySubtitle(secondarySubtitleCandidates.first { $0.index == option.streamIndex })
            closePanel(panel)
        case .secondaryHeader, .searchOnline:
            break
        }
    }

    func handleSubtitleSearchVisibilityChange(_ visible: Bool) {
        if visible {
            focusedField = nil
        } else {
            restoreFocusAfterOverlay()
        }
    }

    func handleSubtitleDeleteStateChange(_ state: PlaybackSession.SubtitleDeleteState) {
        switch state {
        case .confirm:
            Task { @MainActor in focusedField = .deleteCancel }
        case .error:
            Task { @MainActor in focusedField = .deleteDismiss }
        case .deleting:
            focusedField = nil
        case .hidden:
            if !subtitleSearchVisible { restoreFocusAfterOverlay() }
        }
    }

    /// Hold on an external subtitle row asks to delete it and closes the menu.
    func requestSubtitleDeletion(_ option: TrackOption) {
        guard option.isExternal, let index = option.streamIndex else { return }
        openPanel = nil
        panelOptions = []
        onRequestSubtitleDelete(index)
    }

    var isSubtitleDeletePromptVisible: Bool {
        if case .hidden = subtitleDeleteState { return false }
        return true
    }

    static func isSubtitleSearchField(_ field: Field?) -> Bool {
        switch field {
        case .searchResult, .searchRetry: true
        default: false
        }
    }

    static func isSubtitleDeleteField(_ field: Field?) -> Bool {
        switch field {
        case .deleteCancel, .deleteDelete, .deleteDismiss: true
        default: false
        }
    }

    func restoreFocusAfterOverlay() {
        let fallback = Self.focusFallback(preferred: .subtitles, visibility: chipVisibility())
        Task { @MainActor in
            focusedField = fallback
        }
    }

    func openSecondaryPanel() {
        openPanel = .secondarySubtitles
        let options = trackOptions(for: .secondarySubtitles)
        panelOptions = options
        let row = initialRow(for: .secondarySubtitles, options: options)
        Task { @MainActor in
            focusedField = .trackOption(row)
        }
    }

    func returnToSubtitlePanel() {
        openPanel = .subtitles
        panelOptions = trackOptions(for: .subtitles)
        Task { @MainActor in
            focusedField = .secondaryHeader
        }
    }

    // MARK: Visibility
    func handleControlsVisibilityChange(_ visible: Bool) {
        if visible {
            if focusedField == .skip || focusedField == .nextEpisode {
                focusedField = .scrubber
            }
            return
        }
        if hiddenPromptFocus != nil {
            focusHiddenPromptIfNeeded()
        } else if focusedField != .scrubber {
            focusedField = .scrubber
        }
    }

    func showControls() {
        controlsVisible = true
        scheduleAutoHide()
    }

    func hideControls() {
        controlsVisible = false
        openPanel = nil
        panelOptions = []
        if hiddenPromptFocus != nil {
            focusHiddenPromptIfNeeded()
        } else if focusedField != .scrubber {
            focusedField = .scrubber
        }
    }

    func scheduleAutoHide() {
        hideGeneration += 1
    }
}
