//
//  PlaybackQueuePolicy.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure queue lookup for the next playable item.
nonisolated enum PlaybackQueuePolicy {
    static let nextEpisodeWarmWindow: TimeInterval = 90

    static func shouldWarmNextEpisode(
        isWarming: Bool,
        hasWarmed: Bool,
        isEpisode: Bool,
        runtime: TimeInterval?,
        seconds: TimeInterval
    ) -> Bool {
        guard !isWarming, !hasWarmed, isEpisode, let runtime, runtime > 0 else { return false }
        return runtime - seconds <= nextEpisodeWarmWindow
    }

    static func nextIndex(
        queue: [BaseItemDto],
        after queueIndex: Int,
        currentItemID: String?
    ) -> Int? {
        queue.indices.first { $0 > queueIndex && queue[$0].id != currentItemID }
    }

    static func nextItem(
        queue: [BaseItemDto],
        after queueIndex: Int,
        currentItemID: String?
    ) -> BaseItemDto? {
        guard let index = nextIndex(
            queue: queue,
            after: queueIndex,
            currentItemID: currentItemID
        ) else { return nil }
        return queue[index]
    }

    static func stopPosition(
        seconds: TimeInterval,
        lastReported: TimeInterval,
        outroRange: ClosedRange<TimeInterval>?,
        runtime: TimeInterval?
    ) -> TimeInterval {
        let position = seconds > 0 ? seconds : lastReported
        guard let outroRange, outroRange.contains(position) else { return position }
        let runtime = runtime ?? 0
        return runtime > outroRange.upperBound ? runtime : outroRange.upperBound
    }
}
