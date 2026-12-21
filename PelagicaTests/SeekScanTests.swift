import Foundation
import Testing
@testable import Pelagica

@Suite("Seek scan")
struct SeekScanTests {
    private let start = ContinuousClock.now

    @Test func ladderUsesLongRatesFromNinetyMinutes() {
        #expect(SeekReadout.scanRates == [8, 32, 128, 256])
        #expect(SeekReadout.scanRates(durationSeconds: 1_800) == [8, 32, 128])
        #expect(SeekReadout.scanRates(durationSeconds: 5_399) == [8, 32, 128])
        #expect(SeekReadout.scanRates(durationSeconds: 5_400) == [8, 32, 128, 256])
        #expect(SeekReadout.scanRates(durationSeconds: 0) == [8, 32, 128])
    }

    @Test func directionNormalizesToSign() {
        #expect(SeekScan(duration: 600, direction: -5, heldAt: start).direction == -1)
        #expect(SeekScan(duration: 600, direction: 0, heldAt: start).direction == 1)
    }

    @Test func stageClimbsEveryOneAndHalfSeconds() {
        var short = SeekScan(duration: 1_800, direction: 1, heldAt: start)
        #expect(short.rate == 8)
        short.tick(at: start.advanced(by: .milliseconds(1_000)))
        #expect(short.stage == 0)
        short.tick(at: start.advanced(by: .milliseconds(1_500)))
        #expect(short.stage == 1)
        #expect(short.rate == 32)
        short.tick(at: start.advanced(by: .milliseconds(3_000)))
        #expect(short.stage == 2)
        #expect(short.rate == 128)
        short.tick(at: start.advanced(by: .seconds(30)))
        #expect(short.rate == 128)

        var long = SeekScan(duration: 7_200, direction: 1, heldAt: start)
        long.tick(at: start.advanced(by: .milliseconds(4_500)))
        #expect(long.rate == 256)
        long.tick(at: start.advanced(by: .seconds(30)))
        #expect(long.rate == 256)
    }

    @Test func movementUsesElapsedTimeAndSignedRate() {
        var scan = SeekScan(duration: 1_800, direction: -1, heldAt: start)
        #expect(abs(scan.movement(elapsed: 0.08) + 0.64) < 0.000_001)
        #expect(scan.movement(elapsed: 0) == 0)
        scan.tick(at: start.advanced(by: .milliseconds(1_500)))
        #expect(scan.movement(elapsed: 0.5) == -16)
    }

    @Test func releaseLatchesStageAndKeepsScanningHandsFree() {
        var scan = SeekScan(duration: 1_800, direction: 1, heldAt: start)
        scan.tick(at: start.advanced(by: .milliseconds(1_500)))
        #expect(scan.stage == 1)
        scan.release(at: start.advanced(by: .milliseconds(1_500)))
        #expect(!scan.isHeld)
        scan.tick(at: start.advanced(by: .seconds(10)))
        #expect(scan.stage == 1)
        #expect(scan.movement(elapsed: 10) == 320)
        scan.hold(direction: 1, at: start.advanced(by: .seconds(10)))
        #expect(scan.isHeld)
        scan.tick(at: start.advanced(by: .milliseconds(11_500)))
        #expect(scan.stage == 2)
    }

    @Test func holdOtherWayTurnsScanAroundFromTheBottom() {
        var scan = SeekScan(duration: 1_800, direction: 1, heldAt: start)
        scan.release(at: start)
        scan.hold(direction: -1, at: start.advanced(by: .seconds(1)))
        #expect(scan.direction == -1)
        #expect(scan.stage == 0)
    }

    @Test func latchedPressStepsUpDownAndReversesAtBottom() {
        var scan = SeekScan(duration: 7_200, direction: 1, heldAt: start)
        scan.release(at: start)
        scan.press(direction: 1, at: start)
        #expect(scan.stage == 1)
        #expect(scan.direction == 1)
        scan.press(direction: 1, at: start)
        scan.press(direction: 1, at: start)
        #expect(scan.stage == 3)
        scan.press(direction: 1, at: start)
        #expect(scan.stage == 3)
        scan.press(direction: -1, at: start)
        #expect(scan.stage == 2)
        #expect(scan.direction == 1)
        scan.press(direction: -1, at: start)
        scan.press(direction: -1, at: start)
        #expect(scan.stage == 0)
        #expect(scan.direction == 1)
        scan.press(direction: -1, at: start)
        #expect(scan.stage == 0)
        #expect(scan.direction == -1)
    }
}

@Suite("Seek readout and trail")
struct SeekReadoutTrailTests {
    @Test func holdReadoutText() {
        #expect(SeekReadout.holdRateText(8) == "8x")
        #expect(SeekReadout.holdRateText(256) == "256x")
    }

    @Test func trailFractionsFollowRateStages() {
        #expect(SeekReadout.holdStageFraction(8) == 0)
        #expect(SeekReadout.holdStageFraction(32) == 1.0 / 3.0)
        #expect(SeekReadout.holdStageFraction(128) == 2.0 / 3.0)
        #expect(SeekReadout.holdStageFraction(256) == 1)
        #expect(SeekReadout.holdStageFraction(4) == 0)
    }

    @Test func trailOpacityUsesPressAndStageRules() {
        #expect(SeekTrail.opacity(for: .press(seconds: 10, count: 1, direction: 1)) == 0.3)
        #expect(SeekTrail.opacity(for: .hold(rate: 8, direction: 1)) == 0.15)
        #expect(SeekTrail.opacity(for: .hold(rate: 256, direction: 1)) == 0.5)
        #expect(SeekTrail.opacity(for: nil) == nil)
    }
}
