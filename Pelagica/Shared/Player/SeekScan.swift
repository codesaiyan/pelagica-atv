//
//  SeekScan.swift
//  Pelagica
//

import Foundation

/// Pure hold-to-scan seeking state machine.
///
/// A hold starts a preview scan whose stage climbs every `stageInterval`. Release latches the scan
/// at its current stage. While latched, a press in the same direction steps the stage up, and a
/// press in the other direction steps it down or reverses at the bottom stage.
nonisolated struct SeekScan: Equatable, Sendable {
    static let shortRates = [8, 32, 128]
    static let longRates = [8, 32, 128, 256]
    static let longTitleSeconds: TimeInterval = 90 * 60
    static let stageInterval: TimeInterval = 1.5

    let rates: [Int]
    private(set) var direction: Int
    private(set) var stage: Int
    private(set) var stageElapsed: TimeInterval = 0
    private(set) var isLatched = false

    init(duration: TimeInterval, direction: Int) {
        rates = duration >= Self.longTitleSeconds ? Self.longRates : Self.shortRates
        self.direction = direction < 0 ? -1 : 1
        stage = 0
    }

    var rate: Int { rates[stage] }

    /// Advances the scan by real elapsed time and returns the signed seconds to scrub.
    mutating func advance(by delta: TimeInterval) -> TimeInterval {
        guard delta > 0 else { return 0 }
        if !isLatched, stage < rates.count - 1 {
            stageElapsed += delta
            while stageElapsed >= Self.stageInterval, stage < rates.count - 1 {
                stageElapsed -= Self.stageInterval
                stage += 1
            }
        }
        return delta * Double(rate) * Double(direction)
    }

    /// Release latches the current stage, so the scan keeps moving hands-free.
    mutating func release() {
        isLatched = true
    }

    /// Hold again after a latch: resume the preview climb from the current stage.
    mutating func resumeHold() {
        isLatched = false
        stageElapsed = 0
    }

    /// A latched arrow press: same way steps up, other way steps down or reverses at the bottom.
    mutating func press(direction newDirection: Int) {
        guard isLatched else { return }
        let sign = newDirection < 0 ? -1 : 1
        if sign == direction {
            stage = min(stage + 1, rates.count - 1)
        } else if stage > 0 {
            stage -= 1
        } else {
            direction = sign
        }
    }
}
