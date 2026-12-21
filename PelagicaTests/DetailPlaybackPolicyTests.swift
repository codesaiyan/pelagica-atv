import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct DetailPlaybackPolicyTests {
    @Test func watchActionStateForUnwatchedWithoutProgress() {
        let state = DetailPlaybackPolicy.watchActionState(isPlayed: false, hasProgress: false)
        #expect(!state.isPlayed)
        #expect(!state.hasProgress)
        #expect(!state.showsBothActions)
        #expect(state.toggleSetsPlayed)
        #expect(state.icon == "checkmark.circle")
        #expect(state.title == DetailStrings.markWatched)
    }

    @Test func watchActionStateForWatchedAndInProgress() {
        let watched = DetailPlaybackPolicy.watchActionState(isPlayed: true, hasProgress: false)
        #expect(watched.isPlayed)
        #expect(!watched.toggleSetsPlayed)
        #expect(watched.icon == "checkmark.circle.fill")
        #expect(watched.title == DetailStrings.markUnwatched)

        let inProgress = DetailPlaybackPolicy.watchActionState(isPlayed: false, hasProgress: true)
        #expect(inProgress.hasProgress)
        #expect(inProgress.showsBothActions)
        #expect(inProgress.toggleSetsPlayed)
    }

    @Test func episodeToggleFlipsPlayedState() {
        #expect(DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: false))
        #expect(!DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: true))
    }
}
