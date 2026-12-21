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
        audio: true,
        subtitles: true,
        playbackInfo: true
    )

    @Test func chipOrderStartsWithRestart() {
        #expect(PlayerControlsOverlay.chipFields(all) == [
            .restart, .skip, .audio, .subtitles, .playbackInfo
        ])
    }

    @Test func chipOrderSkipsHiddenRestart() {
        let noRestart = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: true,
            audio: true,
            subtitles: false,
            playbackInfo: true
        )
        #expect(PlayerControlsOverlay.chipFields(noRestart) == [.skip, .audio, .playbackInfo])
        let none = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: false,
            audio: false,
            subtitles: false,
            playbackInfo: false
        )
        #expect(PlayerControlsOverlay.chipFields(none).isEmpty)
    }

    @Test func focusFallbackDropsHiddenRestart() {
        #expect(PlayerControlsOverlay.focusFallback(preferred: .restart, visibility: all) == .restart)
        let noRestart = PlayerControlsOverlay.ChipVisibility(
            restart: false,
            skip: true,
            audio: true,
            subtitles: true,
            playbackInfo: true
        )
        #expect(PlayerControlsOverlay.focusFallback(preferred: .restart, visibility: noRestart) == .scrubber)
        #expect(PlayerControlsOverlay.focusFallback(preferred: .scrubber, visibility: noRestart) == .scrubber)
        #expect(PlayerControlsOverlay.focusFallback(preferred: .skip, visibility: noRestart) == .skip)
        #expect(PlayerControlsOverlay.focusFallback(preferred: nil, visibility: noRestart) == .scrubber)
    }
}
