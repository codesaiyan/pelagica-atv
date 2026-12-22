//
//  PlaybackSession+NextEpisode.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

extension PlaybackSession {
    /// Prompt shown by the chrome, or nil while the prompt is hidden or has no successor.
    var activeNextEpisodePrompt: NextEpisodePrompt? {
        guard showNextEpisodePrompt, let nextItem else { return nil }
        return NextEpisodePrompt.make(for: nextItem)
    }

    /// Remaining fraction of the autoplay ring, or nil when no countdown is running.
    var nextEpisodeCountdownProgress: Double? {
        NextEpisodeCountdown.ringTarget(
            remaining: isNextEpisodeCountdownActive ? nextEpisodeCountdownRemaining : 0,
            total: nextEpisodeCountdownTotal
        )
    }

    var effectiveDuration: TimeInterval {
        let runtime = currentItem.runTimeTicks.map { Double($0) / 10_000_000 } ?? 0
        return controller.durationSeconds > 0 ? controller.durationSeconds : runtime
    }

    // MARK: - Lifecycle

    func resetNextEpisodeForLoad() {
        nextEpisodeCountdownTask?.cancel()
        nextEpisodeCountdownTask = nil
        nextEpisodeWarmGeneration += 1
        isWarmingNextEpisode = false
        nextItem = nil
        hasResolvedNextItem = false
        nextQueueIndex = nil
        showNextEpisodePrompt = false
        nextEpisodeCountdownRemaining = 0
        nextEpisodeCountdownTotal = 0
        isNextEpisodeCountdownActive = false
        nextEpisodeCancelled = false
        nextEpisodePromptDismissed = false
        lastPlaybackTimeForNextEpisode = 0
        isAdvancingNextEpisode = false
    }

    func endNextEpisode() {
        nextEpisodeCountdownTask?.cancel()
        nextEpisodeCountdownTask = nil
        nextEpisodeWarmGeneration += 1
        isWarmingNextEpisode = false
    }

    // MARK: - Time ticks

    func handleTimeTick(_ time: TimeInterval) {
        guard isLoaded, activeItemID != nil, time.isFinite else { return }
        if controller.hasStartedPlayback, !hasResolvedNextItem {
            resolveNextItem()
        }
        guard controller.hasStartedPlayback else { return }
        guard nextItem != nil else { return }
        updateNextEpisodePrompt(at: time)
        warmNextEpisodeIfNeeded(at: time)
    }

    /// Resolves the successor once per item after the first frame. Queue playback uses the
    /// next queue entry; otherwise episodes ask the server for the adjacent episode.
    func resolveNextItem() {
        guard !hasResolvedNextItem else { return }
        hasResolvedNextItem = true
        if let index = PlaybackQueuePolicy.nextIndex(
            queue: queue,
            after: queueIndex,
            currentItemID: currentItem.id
        ) {
            nextQueueIndex = index
            nextItem = queue[index]
            return
        }
        guard currentItem.type == .episode else { return }
        let currentID = currentItem.id
        Task { [weak self] in
            guard let self else { return }
            let next = await self.fetchNextEpisode()
            guard !Task.isCancelled, self.currentItem.id == currentID else { return }
            self.nextItem = next
        }
    }

    func updateNextEpisodePrompt(at time: TimeInterval) {
        let remaining = effectiveDuration - time
        let movedBackward = time + 1.0 < lastPlaybackTimeForNextEpisode
        lastPlaybackTimeForNextEpisode = time
        if movedBackward, showNextEpisodePrompt {
            resetNextEpisodePromptState()
        }

        let insideWindow = NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: outroRange?.lowerBound,
            sourceTime: time,
            remainingSeconds: remaining
        )
        // A cancel or dismiss lasts for this pass through the end window only. Scrubbing back
        // out releases the latch, so playing forward again shows the prompt again.
        if nextEpisodeCancelled, !insideWindow { nextEpisodeCancelled = false }
        if nextEpisodePromptDismissed, !insideWindow { nextEpisodePromptDismissed = false }

        guard nextItem != nil, !nextEpisodeCancelled, !nextEpisodePromptDismissed,
              effectiveDuration > 0, remaining > 0 else { return }

        if insideWindow, !showNextEpisodePrompt {
            showNextEpisodePrompt = true
        }
        if insideWindow, nextEpisodeCountdownTask == nil, showNextEpisodePrompt,
           let start = NextEpisodePolicy.countdownStart(
                anchor: NextEpisodePolicy.effectiveAnchor(
                    preferred: NextEpisodePolicy.defaultCountdownAnchor,
                    hasOutroMarker: outroRange != nil
                ),
                lengthSeconds: NextEpisodePolicy.countdownSeconds,
                remainingSeconds: remaining
           ) {
            startNextEpisodeCountdown(from: start)
        }
    }

    /// Warms the resolved successor's PlaybackInfo once it is close enough. Runs from the time
    /// ticks, not the ten-second progress report, so the request is not delayed to report cadence.
    func warmNextEpisodeIfNeeded(at time: TimeInterval) {
        guard let next = nextItem, let nextID = next.id, let client else { return }
        guard !isWarmingNextEpisode, warmedNextEpisode?.itemID != nextID else { return }
        let duration = effectiveDuration
        let remaining = duration - time
        guard duration > 0, remaining > 0 else { return }
        guard NextEpisodePolicy.shouldWarmSuccessor(
            outroStartSeconds: outroRange?.lowerBound,
            sourceTime: time,
            remainingSeconds: remaining
        ) else { return }

        nextEpisodeWarmGeneration += 1
        let generation = nextEpisodeWarmGeneration
        let currentID = currentItem.id
        isWarmingNextEpisode = true
        Task { [weak self] in
            guard let self else { return }
            defer {
                if self.nextEpisodeWarmGeneration == generation {
                    self.isWarmingNextEpisode = false
                }
            }
            let info = await self.fetchWarmedPlaybackInfo(for: nextID, client: client)
            guard
                let info,
                self.nextEpisodeWarmGeneration == generation,
                self.currentItem.id == currentID,
                self.nextItem?.id == nextID
            else { return }
            self.warmedNextEpisode = (nextID, info)
        }
    }

    private func fetchWarmedPlaybackInfo(
        for itemID: String,
        client: JellyfinClient
    ) async -> PlaybackInfoResponse? {
        try? await client.send(Paths.getPostedPlaybackInfo(
            itemID: itemID,
            parameters: .init(
                userID: userID,
                maxStreamingBitrate: Self.maxStreamingBitrate,
                startTimeTicks: 0,
                enableDirectPlay: true,
                enableDirectStream: true,
                enableTranscoding: true,
                allowVideoStreamCopy: true,
                allowAudioStreamCopy: true
            ),
            PlaybackInfoDto(
                allowAudioStreamCopy: true,
                allowVideoStreamCopy: true,
                deviceProfile: Self.deviceProfile,
                enableDirectPlay: true,
                enableDirectStream: true,
                enableTranscoding: true,
                maxStreamingBitrate: Self.maxStreamingBitrate,
                userID: userID
            )
        )).value
    }

    // MARK: - Countdown and advance

    static let countdownTickInterval: Duration = .seconds(1)

    func startNextEpisodeCountdown(from seconds: Int) {
        let start = max(1, seconds)
        nextEpisodeCountdownTask?.cancel()
        nextEpisodeCountdownRemaining = start
        nextEpisodeCountdownTotal = start
        isNextEpisodeCountdownActive = true
        let clock = clock
        nextEpisodeCountdownTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let remaining = self?.nextEpisodeCountdownRemaining, remaining > 0 else { break }
                try? await clock.sleep(for: Self.countdownTickInterval)
                guard !Task.isCancelled else { return }
                self?.nextEpisodeCountdownRemaining -= 1
            }
            guard !Task.isCancelled, let self else { return }
            self.nextEpisodeCountdownTask = nil
            self.isNextEpisodeCountdownActive = false
            self.advanceToNextItem()
        }
    }

    /// Shared transition for Select, countdown zero and end-of-media. The guard ensures the
    /// countdown and the engine's end callback cannot both advance.
    func advanceToNextItem() {
        guard !isAdvancingNextEpisode, let next = nextItem else { return }
        isAdvancingNextEpisode = true
        nextEpisodeCountdownTask?.cancel()
        nextEpisodeCountdownTask = nil
        isNextEpisodeCountdownActive = false
        nextEpisodeCountdownRemaining = 0
        nextEpisodeCountdownTotal = 0
        showNextEpisodePrompt = false
        nextItem = nil
        let queuedIndex = nextQueueIndex
        nextQueueIndex = nil
        reportStopped(seconds: controller.currentSeconds)
        activeItemID = nil
        if !queue.isEmpty, let queuedIndex {
            queueIndex = queuedIndex
        }
        currentItem = next
    }

    /// Menu/Back on the floating prompt cancels this pass. While the source still runs the
    /// episode plays out and the successor still follows at the real end.
    func cancelNextEpisode() {
        resetCountdown()
        showNextEpisodePrompt = false
        if controller.didReachEnd {
            nextEpisodeCancelled = true
            reportStopped(seconds: controller.currentSeconds)
            activeItemID = nil
            isFinished = true
        } else {
            nextEpisodePromptDismissed = true
        }
    }

    /// Scrubbing back out of the window clears the prompt and countdown but not the latches,
    /// so playing forward into the window again opens it again.
    func resetNextEpisodePromptState() {
        resetCountdown()
        showNextEpisodePrompt = false
    }

    private func resetCountdown() {
        nextEpisodeCountdownTask?.cancel()
        nextEpisodeCountdownTask = nil
        isNextEpisodeCountdownActive = false
        nextEpisodeCountdownRemaining = 0
        nextEpisodeCountdownTotal = 0
    }

    // MARK: - End of playback

    func handlePlaybackEnded() {
        guard activeItemID != nil, !isAdvancingNextEpisode else { return }
        let outcome = NextEpisodePolicy.endOfPlaybackOutcome(
            NextEpisodePolicy.EndOfPlaybackState(
                hasStartedPlaying: controller.hasStartedPlayback,
                hasNextEpisode: nextItem != nil,
                advanceCancelled: nextEpisodeCancelled,
                overlayDismissed: nextEpisodePromptDismissed,
                countdownRunning: nextEpisodeCountdownTask != nil,
                overlayVisible: showNextEpisodePrompt
            )
        )
        switch outcome {
        case .ignore:
            break
        case .advanceWithoutOverlay:
            advanceToNextItem()
        case .showOverlayAndAdvance:
            showNextEpisodePrompt = true
            let remaining = effectiveDuration - controller.currentSeconds
            let seconds = min(
                NextEpisodePolicy.countdownSeconds,
                max(1, Int(ceil(max(0, remaining))))
            )
            startNextEpisodeCountdown(from: seconds)
        case .dismissPlayer:
            reportStopped(seconds: controller.currentSeconds)
            activeItemID = nil
            isFinished = true
        }
    }
}
