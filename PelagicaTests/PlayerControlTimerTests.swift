import Clocks
import Foundation
import Testing
@testable import Pelagica

@MainActor
struct PlayerControlTimerTests {
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0

        func bump() {
            lock.lock()
            value += 1
            lock.unlock()
        }

        var count: Int {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }

    @Test func autoHideWaitsForDelayAndChecksCondition() async {
        let clock = TestClock()
        let hidden = Counter()
        let task = Task {
            await PlayerControlsOverlay.runAutoHide(
                clock: clock,
                delay: .seconds(3),
                shouldHide: { true },
                hide: { hidden.bump() }
            )
        }
        try? await Task.sleep(for: .milliseconds(10))
        await clock.advance(by: .milliseconds(2999))
        await Task.yield()
        #expect(hidden.count == 0)
        await clock.advance(by: .milliseconds(1))
        await task.value
        #expect(hidden.count == 1)

        let skipped = Counter()
        let skippedTask = Task {
            await PlayerControlsOverlay.runAutoHide(
                clock: clock,
                delay: .seconds(3),
                shouldHide: { false },
                hide: { skipped.bump() }
            )
        }
        try? await Task.sleep(for: .milliseconds(10))
        await clock.advance(by: .seconds(3))
        await skippedTask.value
        #expect(skipped.count == 0)
    }

    @Test func autoHideCancellationSkipsHide() async {
        let clock = TestClock()
        let hidden = Counter()
        let task = Task {
            await PlayerControlsOverlay.runAutoHide(
                clock: clock,
                delay: .seconds(3),
                shouldHide: { true },
                hide: { hidden.bump() }
            )
        }
        try? await Task.sleep(for: .milliseconds(10))
        task.cancel()
        await clock.advance(by: .seconds(3))
        await task.value
        #expect(hidden.count == 0)
    }

    @Test func holdTicksRepeatOnIntervalUntilStopped() async {
        let clock = TestClock()
        let ticks = Counter()
        let task = Task {
            await PlayerControlsOverlay.runHoldTicks(
                clock: clock,
                interval: .milliseconds(80)
            ) {
                ticks.bump()
                return ticks.count < 3
            }
        }
        try? await Task.sleep(for: .milliseconds(10))
        await clock.advance(by: .milliseconds(79))
        await Task.yield()
        #expect(ticks.count == 0)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { ticks.count == 1 })
        await clock.advance(by: .milliseconds(80))
        #expect(await eventually { ticks.count == 2 })
        await clock.advance(by: .milliseconds(80))
        await task.value
        #expect(ticks.count == 3)
    }

    @Test func scrubCommitWaitsForDelayAndHonorsCancel() async {
        let clock = TestClock()
        let commits = Counter()
        let task = Task {
            await PlayerControlsOverlay.runScrubCommit(
                clock: clock,
                delay: .milliseconds(800)
            ) {
                commits.bump()
            }
        }
        try? await Task.sleep(for: .milliseconds(10))
        await clock.advance(by: .milliseconds(799))
        await Task.yield()
        #expect(commits.count == 0)
        await clock.advance(by: .milliseconds(1))
        await task.value
        #expect(commits.count == 1)

        let cancelled = Counter()
        let cancelledTask = Task {
            await PlayerControlsOverlay.runScrubCommit(
                clock: clock,
                delay: .milliseconds(800)
            ) {
                cancelled.bump()
            }
        }
        try? await Task.sleep(for: .milliseconds(10))
        cancelledTask.cancel()
        await clock.advance(by: .milliseconds(800))
        await cancelledTask.value
        #expect(cancelled.count == 0)
    }

    @Test func burstClearsAfterWindow() async {
        let clock = TestClock()
        let cleared = Counter()
        let task = Task {
            await PlayerControlsOverlay.runBurstClear(
                clock: clock,
                duration: .milliseconds(1200)
            ) {
                cleared.bump()
            }
        }
        try? await Task.sleep(for: .milliseconds(10))
        await clock.advance(by: .milliseconds(1199))
        await Task.yield()
        #expect(cleared.count == 0)
        await clock.advance(by: .milliseconds(1))
        await task.value
        #expect(cleared.count == 1)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
