import Clocks
import Foundation
import Testing
@testable import Pelagica

@MainActor
struct PlaybackInfoPanelTests {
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

    @Test func refreshLoopTicksEachIntervalAndStops() async {
        let clock = TestClock()
        let counter = Counter()
        let task = Task {
            await PlaybackInfoPanel.runRefreshLoop(clock: clock, interval: .seconds(1)) {
                counter.bump()
            }
        }
        await Task.yield()
        #expect(counter.count == 1)

        await clock.advance(by: .milliseconds(999))
        await Task.yield()
        #expect(counter.count == 1)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { counter.count == 2 })

        task.cancel()
        await clock.advance(by: .seconds(1))
        await task.value
        #expect(counter.count == 2)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
