//
//  SeekReadout.swift
//  Pelagica
//

import Foundation

/// How a seek gesture reports itself on the timeline.
nonisolated enum SeekReadout: Equatable, Sendable {
    /// A burst of presses: the interval each one moves, how many have landed, and which way.
    case press(seconds: Int, count: Int, direction: Int)
    /// A held scan at this rate.
    case hold(rate: Int, direction: Int)

    var direction: Int {
        switch self {
        case .press(_, _, let direction), .hold(_, let direction): return direction
        }
    }

    /// What a burst of presses has covered, signed, in place of the press count.
    static func burstTotal(seconds: Int, count: Int, direction: Int) -> String {
        let total = Duration.seconds(seconds * count)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
        return (direction < 0 ? "\u{2212}" : "+") + total
    }

    /// Label for a held scan rate, such as `32x`.
    static func holdRateText(_ rate: Int) -> String {
        "\(rate)x"
    }
}
