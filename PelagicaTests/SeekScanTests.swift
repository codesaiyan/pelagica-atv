import Foundation
import Testing
@testable import Pelagica

@Suite("Seek scan")
struct SeekScanTests {
    @Test func ladderUsesLongRatesFromNinetyMinutes() {
        #expect(SeekScan.shortRates == [8, 32, 128])
        #expect(SeekScan.longRates == [8, 32, 128, 256])
        #expect(SeekScan(duration: 1_800, direction: 1).rates == SeekScan.shortRates)
        #expect(SeekScan(duration: 5_399, direction: 1).rates == SeekScan.shortRates)
        #expect(SeekScan(duration: 5_400, direction: 1).rates == SeekScan.longRates)
        #expect(SeekScan(duration: 0, direction: 1).rates == SeekScan.shortRates)
    }

    @Test func directionNormalizesToSign() {
        #expect(SeekScan(duration: 600, direction: -5).direction == -1)
        #expect(SeekScan(duration: 600, direction: 0).direction == 1)
    }

    @Test func stageClimbsEveryOneAndHalfSeconds() {
        var short = SeekScan(duration: 1_800, direction: 1)
        #expect(short.rate == 8)
        #expect(short.advance(by: 1.0) == 8)
        #expect(short.stage == 0)
        #expect(short.advance(by: 0.5) == 16)
        #expect(short.stage == 1)
        #expect(short.rate == 32)
        #expect(short.advance(by: 1.5) == 192)
        #expect(short.stage == 2)
        #expect(short.rate == 128)
        _ = short.advance(by: 10)
        #expect(short.rate == 128)

        var long = SeekScan(duration: 7_200, direction: 1)
        _ = long.advance(by: 4.5)
        #expect(long.rate == 256)
        _ = long.advance(by: 10)
        #expect(long.rate == 256)
    }

    @Test func advanceMovesByElapsedTimeTimesSignedRate() {
        var scan = SeekScan(duration: 1_800, direction: -1)
        #expect(abs(scan.advance(by: 0.08) + 0.64) < 0.000_001)
        #expect(scan.advance(by: 0) == 0)
        #expect(scan.advance(by: -1) == 0)
    }

    @Test func releaseLatchesStageAndKeepsScanningHandsFree() {
        var scan = SeekScan(duration: 1_800, direction: 1)
        _ = scan.advance(by: 1.5)
        #expect(scan.stage == 1)
        scan.release()
        #expect(scan.isLatched)
        let movement = scan.advance(by: 10)
        #expect(scan.stage == 1)
        #expect(movement == 320)
        scan.resumeHold()
        #expect(!scan.isLatched)
        _ = scan.advance(by: 1.5)
        #expect(scan.stage == 2)
    }

    @Test func latchedPressStepsUpDownAndReversesAtBottom() {
        var scan = SeekScan(duration: 7_200, direction: 1)
        scan.release()
        scan.press(direction: 1)
        #expect(scan.stage == 1)
        #expect(scan.direction == 1)
        scan.press(direction: 1)
        scan.press(direction: 1)
        #expect(scan.stage == 3)
        scan.press(direction: 1)
        #expect(scan.stage == 3)
        scan.press(direction: -1)
        #expect(scan.stage == 2)
        #expect(scan.direction == 1)
        scan.press(direction: -1)
        scan.press(direction: -1)
        #expect(scan.stage == 0)
        #expect(scan.direction == 1)
        scan.press(direction: -1)
        #expect(scan.stage == 0)
        #expect(scan.direction == -1)
    }

    @Test func pressBeforeReleaseDoesNothing() {
        var scan = SeekScan(duration: 1_800, direction: 1)
        scan.press(direction: 1)
        #expect(scan.stage == 0)
        #expect(scan.direction == 1)
    }
}

@Suite("Seek readout and trail")
struct SeekReadoutTrailTests {
    @Test func holdReadoutText() {
        #expect(SeekReadout.holdRateText(8) == "8x")
        #expect(SeekReadout.holdRateText(256) == "256x")
    }

    @Test func trailFractionsFollowRateStages() {
        #expect(SeekTrail.holdStageFraction(8) == 0)
        #expect(SeekTrail.holdStageFraction(32) == 1.0 / 3.0)
        #expect(SeekTrail.holdStageFraction(128) == 2.0 / 3.0)
        #expect(SeekTrail.holdStageFraction(256) == 1)
        #expect(SeekTrail.holdStageFraction(4) == 0)
    }

    @Test func trailOpacityUsesPressAndStageRules() {
        #expect(SeekTrail.opacity(for: .press(seconds: 10, count: 1, direction: 1)) == 0.3)
        #expect(SeekTrail.opacity(for: .hold(rate: 8, direction: 1)) == 0.15)
        #expect(SeekTrail.opacity(for: .hold(rate: 256, direction: 1)) == 0.5)
        #expect(SeekTrail.opacity(for: nil) == nil)
    }
}
