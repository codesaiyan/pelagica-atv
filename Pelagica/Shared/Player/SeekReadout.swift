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

    /// Rates a scan steps through, one stage per press or per hold interval.
    static let scanRates = [8, 32, 128, 256]
    /// The fourth stage joins only on a title this long.
    static let fullScanLadderMinimumSeconds: TimeInterval = 90 * 60
    static let scanStageHoldSeconds: TimeInterval = 1.5

    static func scanRates(durationSeconds: TimeInterval) -> [Int] {
        durationSeconds >= fullScanLadderMinimumSeconds ? scanRates : Array(scanRates.dropLast())
    }

    /// How far up the full ladder `rate` stands, 0 to 1.
    static func holdStageFraction(_ rate: Int) -> Double {
        guard let index = scanRates.lastIndex(where: { $0 <= rate }) else { return 0 }
        return Double(index) / Double(max(1, scanRates.count - 1))
    }
}
