import Clocks
import Foundation
import Testing
@testable import Pelagica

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
