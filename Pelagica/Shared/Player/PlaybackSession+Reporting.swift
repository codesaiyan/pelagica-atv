//
//  PlaybackSession+Reporting.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI
import Nuke
import UIKit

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
        Task {
            _ = try? await client.send(Paths.reportPlaybackStart(state))
        }
    }

    func reportProgress(seconds: TimeInterval, isPaused: Bool) {
        warmNextEpisodeIfNeeded(at: seconds)
        guard let client, let itemID = activeItemID, let mediaSourceID = currentMediaSourceID else { return }
        // A position of 0 is the item's own resume point, so a pause before the first tick must not send it.
        guard seconds > 0 else { return }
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
        let appState = appState
        Task {
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            _ = try? await client.send(Paths.reportPlaybackProgress(state))
        }
    }

    /// Asks for the next episode's PlaybackInfo while this one still plays, so the change costs no
    /// request and no wait. Episodes only, in the last 90 seconds.
    func warmNextEpisodeIfNeeded(at seconds: TimeInterval) {
        guard !isWarmingNextEpisode, warmedNextEpisode == nil, currentItem.type == .episode,
              let client,
              let runtime = currentItem.runTimeTicks.map({ Double($0) / 10_000_000 }), runtime > 0,
              runtime - seconds <= 90
        else { return }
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
        var position = seconds > 0 ? seconds : lastReportedSeconds
        // Stopping in the credits means the title is over. That playhead can sit short of the server's
        // played line, which leaves the title half watched, so report the end of the title.
        if let outroRange, outroRange.contains(position) {
            let runtime = currentItem.runTimeTicks.map { Double($0) / 10_000_000 } ?? 0
            position = runtime > outroRange.upperBound ? runtime : outroRange.upperBound
        }
        let info = PlaybackStopInfo(
            item: currentItem,
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: currentPlaySessionID,
            positionTicks: Int(position * 10_000_000)
        )
        let appState = appState
        let positionTicks = Int(position * 10_000_000)
        Task {
            _ = try? await client.send(Paths.reportPlaybackStopped(info))
            await appState?.mirror.markLocalUserData(itemID: itemID, playbackPositionTicks: positionTicks)
            appState?.notifyWatchStateChanged()
        }
    }
}
