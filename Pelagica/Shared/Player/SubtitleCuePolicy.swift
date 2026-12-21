//
//  SubtitleCuePolicy.swift
//  Pelagica
//

import Foundation

/// Pure subtitle-cue lookup for the current playback time.
nonisolated enum SubtitleCuePolicy {
    static func maxSpan<Cue>(
        in cues: [Cue],
        startTime: KeyPath<Cue, TimeInterval>,
        endTime: KeyPath<Cue, TimeInterval>
    ) -> TimeInterval {
        cues.reduce(0) { max($0, $1[keyPath: endTime] - $1[keyPath: startTime]) }
    }

    /// Every cue on screen at `time`, in track order.
    ///
    /// Cues are sorted by start time. Binary search finds the first cue after `time`, then the
    /// walk back stops after `maxSpan` seconds, so this never scans the whole track.
    static func activeCues<Cue>(
        in cues: [Cue],
        at time: TimeInterval,
        maxSpan: TimeInterval,
        startTime: KeyPath<Cue, TimeInterval>,
        endTime: KeyPath<Cue, TimeInterval>
    ) -> [Cue] {
        guard !cues.isEmpty else { return [] }
        var low = 0
        var high = cues.count
        while low < high {
            let middle = (low + high) / 2
            if cues[middle][keyPath: startTime] > time {
                high = middle
            } else {
                low = middle + 1
            }
        }
        var active: [Cue] = []
        var index = low - 1
        while index >= 0, cues[index][keyPath: startTime] >= time - maxSpan {
            if cues[index][keyPath: endTime] >= time {
                active.append(cues[index])
            }
            index -= 1
        }
        active.reverse()
        return active
    }
}
