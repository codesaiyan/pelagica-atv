//
//  PlaybackSession+Reporting.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI
import Nuke

extension PlaybackSession {
    // MARK: - Playback reporting

    func reportPlaybackStarted(positionTicks: Int) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        lastReportedSeconds = Double(positionTicks) / 10_000_000
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: true,
            isPaused: false,
            // The item carries the real runtime, which the server uses for its 80% played mark.
            item: currentItem,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playMethod: playMethod,
            playSessionID: currentPlaySessionID,
            positionTicks: positionTicks,
            subtitleStreamIndex: selectedSubtitleStreamIndex
        )
        enqueueReport(.started(client: client, state: state))
    }

    /// Restart sends zero on purpose, so the server moves the resume point back to the start.
    func reportRestart() {
        reportProgress(seconds: 0, isPaused: false, allowZero: true)
    }

    func reportProgress(seconds: TimeInterval, isPaused: Bool, allowZero: Bool = false) {
        warmNextEpisodeIfNeeded(at: seconds)
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        // A position of 0 is the item's own resume point, so a pause before the first tick must not send it.
        guard seconds > 0 || allowZero else { return }
        lastReportedSeconds = seconds
        let state = PlaybackStateInfo(
            audioStreamIndex: selectedAudioStreamIndex,
            canSeek: true,
            isPaused: isPaused,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playMethod: playMethod,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(seconds * 10_000_000),
            subtitleStreamIndex: selectedSubtitleStreamIndex
        )
        let positionTicks = Int(seconds * 10_000_000)
        enqueueReport(.progress(
            client: client,
            appState: appState,
            state: state,
            itemID: itemID,
            positionTicks: positionTicks
        ))
    }

    /// Asks for the next episode's PlaybackInfo while this one still plays, so the change costs no
    /// request and no wait. Episodes only, in the last 90 seconds.
    func warmNextEpisodeIfNeeded(at seconds: TimeInterval) {
        guard PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: isWarmingNextEpisode,
            hasWarmed: warmedNextEpisode != nil,
            isEpisode: currentItem.type == .episode,
            runtime: currentItem.runTimeTicks.map { Double($0) / 10_000_000 },
            seconds: seconds
        ), let client else { return }
        isWarmingNextEpisode = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.isWarmingNextEpisode = false }
            guard let next = await self.fetchNextEpisode(), let id = next.id else { return }
            let info = try? await client.send(Paths.getPostedPlaybackInfo(
                itemID: id,
                parameters: .init(
                    userID: self.userID,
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
                    userID: self.userID
                )
            )).value
            if let info { self.warmedNextEpisode = (id, info) }
        }
    }

    func reportStopped(seconds: TimeInterval) {
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        // A player torn down before its first tick reads 0. Zero would wipe the resume point, so send the
        // last position the server already knows instead.
        // Stopping in the credits means the title is over. That playhead can sit short of the server's
        // played line, which leaves the title half watched, so report the end of the title.
        let position = PlaybackQueuePolicy.stopPosition(
            seconds: seconds,
            lastReported: lastReportedSeconds,
            outroRange: outroRange,
            runtime: currentItem.runTimeTicks.map { Double($0) / 10_000_000 }
        )
        let info = PlaybackStopInfo(
            item: currentItem,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(position * 10_000_000)
        )
        let positionTicks = Int(position * 10_000_000)
        enqueueReport(.stopped(
            client: client,
            appState: appState,
            info: info,
            itemID: itemID,
            positionTicks: positionTicks
        ))
    }

    // MARK: - Serial reporter

    /// One reporter sends reports in order. While one is in flight, a newer progress replaces
    /// the waiting progress so only the latest position is sent next.
    private func enqueueReport(_ report: PendingReport) {
        if case .progress = report,
           let last = pendingReports.indices.last,
           case .progress = pendingReports[last] {
            pendingReports[last] = report
        } else {
            if case .stopped = report {
                pendingReports.removeAll {
                    if case .progress = $0 { return true }
                    return false
                }
            }
            pendingReports.append(report)
        }
        guard reportTask == nil else { return }
        reportTask = Task { [weak self] in
            await self?.drainReports()
        }
    }

    private func drainReports() async {
        while !pendingReports.isEmpty {
            let report = pendingReports.removeFirst()
            await send(report)
        }
        reportTask = nil
    }

    private func send(_ report: PendingReport) async {
        switch report {
        case let .started(client, state):
            _ = try? await client.send(Paths.reportPlaybackStart(state))
        case let .progress(client, appState, state, itemID, positionTicks):
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            _ = try? await client.send(Paths.reportPlaybackProgress(state))
        case let .stopped(client, appState, info, itemID, positionTicks):
            _ = try? await client.send(Paths.reportPlaybackStopped(info))
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            appState?.notifyWatchStateChanged()
        }
    }
}
