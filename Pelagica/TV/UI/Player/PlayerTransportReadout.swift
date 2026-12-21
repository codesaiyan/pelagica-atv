//
//  PlayerTransportReadout.swift
//  Pelagica
//

import SwiftUI

/// Pure rules for what the timeline readout shows from a press burst or a held scan.
nonisolated struct PlayerTransportReadout: Equatable, Sendable {
    struct PressBurst: Equatable, Sendable {
        let direction: Int
        let count: Int

        func adding(direction: Int) -> PressBurst {
            self.direction == direction
                ? PressBurst(direction: direction, count: count + 1)
                : PressBurst(direction: direction, count: 1)
        }
    }

    static func readout(
        scan: SeekScan?,
        burst: PressBurst?,
        jumpSeconds: TimeInterval
    ) -> SeekReadout? {
        if let scan {
            return .hold(rate: scan.rate, direction: scan.direction)
        }
        if let burst, burst.count > 0 {
            return .press(seconds: Int(jumpSeconds), count: burst.count, direction: burst.direction)
        }
        return nil
    }
}
