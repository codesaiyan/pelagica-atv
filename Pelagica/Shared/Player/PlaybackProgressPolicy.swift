//
//  PlaybackProgressPolicy.swift
//  Pelagica
//

import Foundation

/// Pure progress-report timing for the player engine clock.
nonisolated enum PlaybackProgressPolicy {
    static let firstReportSeconds: TimeInterval = 2
    static let reportIntervalSeconds: TimeInterval = 10

    static func isReportDue(currentSeconds: TimeInterval, lastReported: TimeInterval) -> Bool {
        lastReported == 0
            ? currentSeconds >= firstReportSeconds
            : currentSeconds - lastReported >= reportIntervalSeconds
    }
}
