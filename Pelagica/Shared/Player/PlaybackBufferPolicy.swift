//
//  PlaybackBufferPolicy.swift
//  Pelagica
//

import Foundation

/// Pure position of the buffered-ahead point on the timeline, in 0...1.
nonisolated enum PlaybackBufferPolicy {
    static func fraction(buffered: TimeInterval, duration: TimeInterval) -> Double {
        guard duration > 0, buffered > 0 else { return 0 }
        return min(max(buffered / duration, 0), 1)
    }
}
