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
}
