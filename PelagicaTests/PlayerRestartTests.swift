import Foundation
import Testing
@testable import Pelagica

@Suite("Player restart")
struct PlayerRestartPolicyTests {
    @Test func restartShowsOnlyAfterStartAndPastZero() {
        #expect(!PlayerRestartPolicy.isVisible(hasStarted: false, position: 30))
        #expect(!PlayerRestartPolicy.isVisible(hasStarted: true, position: 0))
        #expect(!PlayerRestartPolicy.isVisible(hasStarted: true, position: -1))
        #expect(PlayerRestartPolicy.isVisible(hasStarted: true, position: 0.5))
        #expect(PlayerRestartPolicy.isVisible(hasStarted: true, position: 30))
    }

    @Test func restartChipFaceUsesLabelAndGlyph() {
        #expect(PlayerChipFace.restart.label == Strings.Player.restart)
        #expect(PlayerChipFace.restart.label == "Restart")
        #expect(PlayerChipFace.restart.icon == "arrow.counterclockwise")
        #expect(!PlayerChipFace.restart.isNoted)
    }
}

@MainActor
@Suite("Player chip focus order")
struct PlayerChipFocusOrderTests {
    private let all = PlayerControlsOverlay.ChipVisibility(
        restart: true,
        skip: true,
        nextEpisode: true,
        audio: true,
        subtitles: true,
        upscaling: true,
        playbackInfo: true
    )

    @Test func chipOrderStartsWithRestart() {
        #expect(PlayerControlsOverlay.chipFields(all) == [
            .restart, .skip, .nextEpisode, .audio, .subtitles, .upscaling, .playbackInfo
        ])
    }

    @Test func chipOrderSkipsHiddenRestart() {
        let noRestart = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: true,
            nextEpisode: true,
            audio: true,
            subtitles: false,
            upscaling: false,
            playbackInfo: true
        )
        #expect(PlayerControlsOverlay.chipFields(noRestart) == [.skip, .nextEpisode, .audio, .playbackInfo])
        let none = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: false,
            nextEpisode: false,
            audio: false,
            subtitles: false,
            upscaling: false,
            playbackInfo: false
        )
        #expect(PlayerControlsOverlay.chipFields(none).isEmpty)
    }

    @Test func focusFallbackDropsHiddenRestart() {
        #expect(PlayerControlsOverlay.focusFallback(preferred: .restart, visibility: all) == .restart)
        #expect(PlayerControlsOverlay.focusFallback(preferred: .nextEpisode, visibility: all) == .nextEpisode)
        let noRestart = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: true,
            nextEpisode: true,
            audio: true,
            subtitles: true,
            upscaling: true,
            playbackInfo: true
        )
        #expect(PlayerControlsOverlay.focusFallback(preferred: .restart, visibility: noRestart) == .scrubber)
        #expect(PlayerControlsOverlay.focusFallback(preferred: .scrubber, visibility: noRestart) == .scrubber)
        #expect(PlayerControlsOverlay.focusFallback(preferred: .skip, visibility: noRestart) == .skip)
        #expect(PlayerControlsOverlay.focusFallback(preferred: nil, visibility: noRestart) == .scrubber)
        let noNext = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: true,
            nextEpisode: false,
            audio: true,
            subtitles: true,
            upscaling: true,
            playbackInfo: true
        )
        #expect(PlayerControlsOverlay.focusFallback(preferred: .nextEpisode, visibility: noNext) == .scrubber)
    }

    @Test func hiddenPromptFocusFollowsVisiblePill() {
        #expect(PlayerControlsOverlay.hiddenPromptFocusTarget(
            hasSkipSegment: true, hasNextEpisode: false
        ) == .skip)
        #expect(PlayerControlsOverlay.hiddenPromptFocusTarget(
            hasSkipSegment: false, hasNextEpisode: true
        ) == .nextEpisode)
        #expect(PlayerControlsOverlay.hiddenPromptFocusTarget(
            hasSkipSegment: true, hasNextEpisode: true
        ) == .nextEpisode)
        #expect(PlayerControlsOverlay.hiddenPromptFocusTarget(
            hasSkipSegment: false, hasNextEpisode: false
        ) == nil)
    }

    @Test func nextEpisodeReplacesSkipSegment() {
        #expect(PlayerControlsOverlay.showsSkipSegment(
            hasActiveSkipSegment: true, hasNextEpisode: false
        ))
        #expect(!PlayerControlsOverlay.showsSkipSegment(
            hasActiveSkipSegment: true, hasNextEpisode: true
        ))
        #expect(!PlayerControlsOverlay.showsSkipSegment(
            hasActiveSkipSegment: false, hasNextEpisode: true
        ))
        #expect(!PlayerControlsOverlay.showsSkipSegment(
            hasActiveSkipSegment: false, hasNextEpisode: false
        ))
    }

    @Test func hiddenSelectPrefersNextEpisodeThenSkipThenToggles() {
        #expect(PlayerControlsOverlay.hiddenSelectAction(
            hasSkipSegment: true, hasNextEpisode: true
        ) == .playNextEpisode)
        #expect(PlayerControlsOverlay.hiddenSelectAction(
            hasSkipSegment: true, hasNextEpisode: false
        ) == .skipSegment)
        #expect(PlayerControlsOverlay.hiddenSelectAction(
            hasSkipSegment: false, hasNextEpisode: true
        ) == .playNextEpisode)
        #expect(PlayerControlsOverlay.hiddenSelectAction(
            hasSkipSegment: false, hasNextEpisode: false
        ) == .togglePlayback)
    }
}
