//
//  PlaybackQueuePolicy.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure queue lookup for the next playable item.
nonisolated enum PlaybackQueuePolicy {
    static func nextIndex(
        queue: [BaseItemDto],
        after queueIndex: Int,
        currentItemID: String?
    ) -> Int? {
        queue.indices
            .filter { $0 > queueIndex && queue[$0].id != currentItemID }
            .first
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
