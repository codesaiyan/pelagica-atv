//
//  SeekScan.swift
//  Pelagica
//

import Foundation

/// Pure hold-to-scan seeking state machine.
///
/// Holding a direction starts the scan and climbs a stage every `scanStageHoldSeconds`. Release
/// latches the scan at the stage it reached, so the scan keeps running hands-free. A press the same
/// way steps up, a press the other way steps down and, from the bottom stage, turns the scan around.
nonisolated struct SeekScan: Equatable, Sendable {
    let rates: [Int]
    private(set) var stage = 0
    private(set) var direction: Int
    private var holdBegan: ContinuousClock.Instant?
    private var holdStartStage = 0

    init(rates: [Int], direction: Int, heldAt: ContinuousClock.Instant) {
        self.rates = rates
        self.direction = direction < 0 ? -1 : 1
        holdBegan = heldAt
    }

    init(duration: TimeInterval, direction: Int, heldAt: ContinuousClock.Instant) {
        self.init(
            rates: SeekReadout.scanRates(durationSeconds: duration),
            direction: direction,
            heldAt: heldAt
        )
    }

    var rate: Int { rates[stage] }
    var isHeld: Bool { holdBegan != nil }

    /// A hold while the scan runs: the same way climbs on from where it stands, the other way turns
    /// it around from the bottom stage.
    mutating func hold(direction: Int, at now: ContinuousClock.Instant) {
        let direction = direction < 0 ? -1 : 1
        if direction != self.direction {
            self.direction = direction
            stage = 0
        }
        holdBegan = now
        holdStartStage = stage
    }

    /// Release latches the current stage after accounting for the last hold interval.
    mutating func release(at now: ContinuousClock.Instant) {
        tick(at: now)
        holdBegan = nil
    }

    /// A latched arrow press: same way steps up, other way steps down or reverses at the bottom.
    mutating func press(direction: Int, at now: ContinuousClock.Instant) {
        tick(at: now)
        if (direction < 0 ? -1 : 1) == self.direction {
            stage = min(stage + 1, rates.count - 1)
        } else if stage > 0 {
            stage -= 1
        } else {
            self.direction = -self.direction
        }
        if holdBegan != nil {
            holdBegan = now
            holdStartStage = stage
        }
    }

    mutating func tick(at now: ContinuousClock.Instant) {
        guard let holdBegan else { return }
        let climbed = Int(holdBegan.duration(to: now) / .seconds(SeekReadout.scanStageHoldSeconds))
        stage = min(rates.count - 1, holdStartStage + climbed)
    }

    /// Signed seconds to move for real elapsed time, at the current rate and direction.
    func movement(elapsed: TimeInterval) -> TimeInterval {
        elapsed * Double(rate) * Double(direction)
    }
}
