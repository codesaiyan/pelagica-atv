import Clocks
import Testing
@testable import Pelagica

@MainActor
struct SearchModelTests {
    private actor Flag {
        private(set) var value = false

        func set() {
            value = true
        }
    }

    @Test func searchWaitsForDebounceClock() async throws {
        let clock = TestClock()
        let model = SearchModel(clock: clock)
        model.query = "matrix"
        let done = Flag()
        let task = Task {
            await model.search()
            await done.set()
        }
        await Task.yield()
        let doneAtStart = await done.value
        #expect(!doneAtStart)
        await clock.advance(by: .milliseconds(299))
        await Task.yield()
        let doneBeforeDebounce = await done.value
        #expect(!doneBeforeDebounce)
        await clock.advance(by: .milliseconds(1))
        await task.value
        let doneAfterDebounce = await done.value
        #expect(doneAfterDebounce)
        #expect(!model.isLoading)
    }
}
