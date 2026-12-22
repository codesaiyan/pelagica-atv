import Clocks
import Foundation
import Testing
@testable import Pelagica

private actor Latch {
    private var continuation: CheckedContinuation<Void, Never>?
    private var opened = false

    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func open() {
        opened = true
        continuation?.resume()
        continuation = nil
    }
}

private actor Flag {
    private(set) var value = false

    func set() {
        value = true
    }
}

private nonisolated func waitForSignal(_ semaphore: DispatchSemaphore) {
    semaphore.wait()
}

@MainActor
struct RuntimeAuditTests {
    @Test func mirrorChangesAffectHomeExceptFavorites() {
        #expect(MirrorChange.Kind.views.affectsHome)
        #expect(MirrorChange.Kind.continueWatching.affectsHome)
        #expect(MirrorChange.Kind.library("lib").affectsHome)
        #expect(MirrorChange.Kind.items.affectsHome)
        #expect(!MirrorChange.Kind.favorites.affectsHome)
    }

    @Test func coordinatorPauseBlocksRefreshAndResumeClearsPause() async {
        let coordinator = MirrorCoordinator()
        coordinator.pauseSync()
        #expect(coordinator.isPaused)
        coordinator.refresh()
        #expect(coordinator.syncTask == nil)
        await coordinator.resumeSync()
        #expect(!coordinator.isPaused)
    }

    @Test func coordinatorPauseAndDrainWaitsForCancelledTask() async throws {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }
        let coordinator = MirrorCoordinator()
        coordinator.database = database
        let latch = Latch()
        let finished = Flag()
        coordinator.syncTask = Task { await latch.wait() }
        let drain = Task {
            await coordinator.pauseSyncAndDrain()
            await finished.set()
        }
        await Task.yield()
        #expect(coordinator.isPaused)
        #expect(coordinator.syncTask?.isCancelled == true)
        try? await Task.sleep(for: .milliseconds(20))
        let doneEarly = await finished.value
        #expect(!doneEarly)

        await latch.open()
        await drain.value
        let done = await finished.value
        #expect(done)
    }

    @Test func coordinatorPauseAndDrainWaitsForDatabaseIdle() async throws {
        let profileID = UUID()
        let database = try MirrorDatabase(profileID: profileID)
        defer { MirrorDatabase.removeFiles(profileID: profileID) }
        let coordinator = MirrorCoordinator()
        coordinator.database = database
        let started = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = Flag()
        let readTask = Task {
            await database.read({ _ in
                started.signal()
                release.wait()
                return true
            }, fallback: false)
        }
        await Task.detached { waitForSignal(started) }.value
        let drain = Task {
            await coordinator.pauseSyncAndDrain()
            await finished.set()
        }
        try? await Task.sleep(for: .milliseconds(20))
        let doneEarly = await finished.value
        #expect(!doneEarly)

        release.signal()
        _ = await readTask.value
        await drain.value
        let done = await finished.value
        #expect(done)
    }

    @Test func coordinatorChangeFlushDebouncesWithTestClock() async {
        let clock = TestClock()
        let coordinator = MirrorCoordinator(clock: clock)
        coordinator.receiveChange(.items)
        await clock.advance(by: .milliseconds(60))
        coordinator.receiveChange(.continueWatching)
        await clock.advance(by: .milliseconds(60))
        await Task.yield()
        #expect(coordinator.revision == 0)
        await clock.advance(by: .milliseconds(40))
        #expect(await eventually { coordinator.revision == 1 })
        let lastKind = coordinator.lastChange?.kind
        if case .continueWatching = lastKind {} else {
            Issue.record("Expected continueWatching, got \(String(describing: lastKind))")
        }
    }

    @Test func coordinatorNextUpCooldownReschedulesWithTestClock() async throws {
        let clock = TestClock()
        let coordinator = MirrorCoordinator(clock: clock)
        coordinator.activeProfile = Profile(
            id: UUID(),
            serverURL: try #require(URL(string: "https://example.test")),
            serverName: "Test",
            userID: "user-1",
            userName: "User",
            imageTag: nil
        )
        coordinator.requestNextUpRefresh()
        let first = coordinator.nextUpTask
        await clock.advance(by: .milliseconds(1000))
        coordinator.requestNextUpRefresh()
        let second = coordinator.nextUpTask
        #expect(first?.isCancelled == true)
        #expect(second != nil)
        await clock.advance(by: .milliseconds(1500))
        await second?.value
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
