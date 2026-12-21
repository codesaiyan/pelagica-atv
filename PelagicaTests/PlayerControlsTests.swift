import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct PlayerControlsTests {
    private func audioStream(index: Int, title: String? = nil, language: String? = nil) -> MediaStream {
        MediaStream(index: index, language: language, title: title, type: .audio)
    }

    private func subtitleStream(index: Int, title: String? = nil, language: String? = nil) -> MediaStream {
        MediaStream(index: index, language: language, title: title, type: .subtitle)
    }

    private func makeOverlay(
        audioStreams: [MediaStream] = [],
        selectedAudioIndex: Int? = nil,
        subtitleStreams: [MediaStream] = [],
        selectedSubtitleIndex: Int? = nil
    ) -> PlayerControlsOverlay {
        PlayerControlsOverlay(
            controller: PlayerEngineController(),
            title: "Title",
            subtitle: nil,
            overview: nil,
            audioStreams: audioStreams,
            selectedAudioIndex: selectedAudioIndex,
            subtitleStreams: subtitleStreams,
            selectedSubtitleIndex: selectedSubtitleIndex,
            introRange: nil,
            outroRange: nil,
            trickplay: nil,
            playbackInfo: nil,
            onSelectAudio: { _ in },
            onSelectSubtitle: { _ in },
            onClose: {}
        )
    }

    // MARK: Timeline

    @Test func testTimelineFormatUsesMinutesAndHours() {
        #expect(ScrubberBar.format(0) == "0:00")
        #expect(ScrubberBar.format(59) == "0:59")
        #expect(ScrubberBar.format(65) == "1:05")
        #expect(ScrubberBar.format(3600) == "1:00:00")
        #expect(ScrubberBar.format(3661) == "1:01:01")
    }

    @Test func testScrubFractionClampsToTimeline() {
        #expect(ScrubberBar.fraction(of: 25, duration: 100) == 0.25)
        #expect(ScrubberBar.fraction(of: -5, duration: 100) == 0)
        #expect(ScrubberBar.fraction(of: 150, duration: 100) == 1)
        #expect(ScrubberBar.fraction(of: 25, duration: 0) == 0)
        #expect(ScrubberBar.fraction(of: 25, duration: -10) == 0)
    }

    @Test func testPlaybackScrubPolicyClampsAndReports() {
        #expect(PlaybackScrubPolicy.seekTarget(seconds: -5, duration: 100) == 0)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 150, duration: 100) == 99)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 25, duration: 0) == 25)
        #expect(PlaybackScrubPolicy.shouldReport(seconds: 11, lastReported: 10))
        #expect(!PlaybackScrubPolicy.shouldReport(seconds: 10.5, lastReported: 10))
    }

    @Test func testElapsedLabelWidthExpandsWhilePausedOrScrubbing() {
        #expect(ScrubberBar.elapsedLabelWidth(isPaused: false, isScrubbing: false) == 110)
        #expect(ScrubberBar.elapsedLabelWidth(isPaused: true, isScrubbing: false) == 150)
        #expect(ScrubberBar.elapsedLabelWidth(isPaused: false, isScrubbing: true) == 150)
    }

    @Test func testElapsedLabelStaysInsideTimeline() {
        #expect(ScrubberBar.elapsedLabelX(playheadX: 10, elapsedWidth: 110, trackWidth: 1000) == 0)
        #expect(ScrubberBar.elapsedLabelX(playheadX: 500, elapsedWidth: 110, trackWidth: 1000) == 445)
        #expect(ScrubberBar.elapsedLabelX(playheadX: 990, elapsedWidth: 110, trackWidth: 1000) == 890)
    }

    @Test func testRemainingLabelHidesNearTheEnd() {
        #expect(!ScrubberBar.isRemainingLabelHidden(
            elapsedX: 445, elapsedWidth: 110, elapsedContentWidth: 60,
            trackWidth: 1000, remainingWidth: 55
        ))
        #expect(ScrubberBar.isRemainingLabelHidden(
            elapsedX: 890, elapsedWidth: 110, elapsedContentWidth: 60,
            trackWidth: 1000, remainingWidth: 55
        ))
    }

    // MARK: Scrub preview

    @Test func testScrubPreviewKeepsHeightAndFitsAspect() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 180)
        #expect(abs(size.width - 200 * 16 / 9) < 0.01)
        #expect(abs(size.height - 200) < 0.01)
    }

    @Test func testScrubPreviewCapsWidthForWideVideo() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 100)
        #expect(size.width == 420)
        #expect(abs(size.height - 420 * 100 / 320) < 0.01)
    }

    @Test func testScrubPreviewFallsBackToWideAspectWithoutHeight() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 0)
        #expect(abs(size.width - 200 * 16 / 9) < 0.01)
        #expect(abs(size.height - 200) < 0.01)
    }

    // MARK: Track panel

    @Test func testTrackPanelTitles() {
        #expect(PlayerControlsOverlay.TrackPanel.audio.title == Strings.Player.audiotracks)
        #expect(PlayerControlsOverlay.TrackPanel.subtitles.title == Strings.Common.subtitles)
    }

    @Test func testAudioOptionsMapStreamsAndSelectedIndex() {
        let overlay = makeOverlay(
            audioStreams: [
                audioStream(index: 1, language: "eng"),
                audioStream(index: 2)
            ],
            selectedAudioIndex: 2
        )
        let options = overlay.trackOptions(for: .audio)
        #expect(options.map(\.streamIndex) == [1, 2])
        #expect(options.map(\.title) == ["eng", "Audio 2"])
        #expect(options.map(\.id) == [1, 2])
        #expect(overlay.selectedIndex(for: .audio) == 2)
        #expect(overlay.initialRow(for: .audio) == 2)
    }

    @Test func testAudioInitialRowFallsBackToFirstOption() {
        let overlay = makeOverlay(
            audioStreams: [
                audioStream(index: 1, language: "eng"),
                audioStream(index: 2, language: "jpn")
            ],
            selectedAudioIndex: 99
        )
        #expect(overlay.initialRow(for: .audio) == 1)
        #expect(makeOverlay().trackOptions(for: .audio).isEmpty)
        #expect(makeOverlay().initialRow(for: .audio) == nil)
    }

    @Test func testSubtitleOptionsStartWithOff() {
        let overlay = makeOverlay(
            subtitleStreams: [
                subtitleStream(index: 2, language: "eng"),
                subtitleStream(index: 3)
            ],
            selectedSubtitleIndex: 3
        )
        let options = overlay.trackOptions(for: .subtitles)
        #expect(options.map(\.streamIndex) == [nil, 2, 3])
        #expect(options.map(\.title) == ["Off", "eng", "Subtitle 3"])
        #expect(options.map(\.id) == [-1, 2, 3])
        #expect(overlay.selectedIndex(for: .subtitles) == 3)
        #expect(overlay.initialRow(for: .subtitles) == 3)
    }

    @Test func testSubtitlesInitialRowUsesSelectionOrOff() {
        let overlay = makeOverlay(subtitleStreams: [subtitleStream(index: 2, language: "eng")])
        #expect(overlay.initialRow(for: .subtitles) == nil)

        let selected = makeOverlay(
            subtitleStreams: [subtitleStream(index: 2, language: "eng")],
            selectedSubtitleIndex: 2
        )
        #expect(selected.initialRow(for: .subtitles) == 2)
    }
}
