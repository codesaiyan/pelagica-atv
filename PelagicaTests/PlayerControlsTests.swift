import CoreGraphics
import Foundation
import JellyfinAPI
import SwiftUI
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
        selectedSubtitleIndex: Int? = nil,
        secondarySubtitleCandidates: [MediaStream] = [],
        selectedSecondarySubtitleIndex: Int? = nil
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
            supportsSubtitleSearch: true,
            secondarySubtitleCandidates: secondarySubtitleCandidates,
            selectedSecondarySubtitleIndex: selectedSecondarySubtitleIndex,
            subtitleSearchVisible: false,
            subtitleSearchState: .idle,
            subtitleSearchLanguage: "eng",
            subtitleDeleteState: .hidden,
            introRange: nil,
            outroRange: nil,
            scrubPreview: ScrubPreviewProvider(),
            playbackInfo: nil,
            nextEpisode: nil,
            nextEpisodeCountdownProgress: nil,
            upscaleToggleState: nil,
            onToggleUpscaling: {},
            onSelectAudio: { _ in },
            onSelectSubtitle: { _ in },
            onSelectSecondarySubtitle: { _ in },
            onPresentSubtitleSearch: {},
            onDismissSubtitleSearch: {},
            onSelectSubtitleSearchLanguage: { _ in },
            onDownloadRemoteSubtitle: { _ in },
            onRetrySubtitleDownload: {},
            onRequestSubtitleDelete: { _ in },
            onConfirmSubtitleDelete: {},
            onDismissSubtitleDelete: {},
            onPlayNextEpisode: {},
            onCancelNextEpisode: {},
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

    // MARK: Seek readout and chips

    @Test func testSkipGlyphUsesNumberedSymbols() {
        #expect(SkipGlyph.name(seconds: 10, direction: -1) == "gobackward.10")
        #expect(SkipGlyph.name(seconds: 30, direction: 1) == "goforward.30")
        #expect(SkipGlyph.name(seconds: 7, direction: 1) == "goforward")
        #expect(SkipGlyph.name(seconds: 7, direction: -1) == "gobackward")
    }

    @Test func testSeekReadoutReportsDirection() {
        #expect(SeekReadout.press(seconds: 10, count: 2, direction: -1).direction == -1)
        #expect(SeekReadout.hold(rate: 32, direction: 1).direction == 1)
    }

    @Test func testChipFacesShowTrackNameAndNotedState() {
        #expect(PlayerChipFace.audio(trackName: "English").label == "Audio: English")
        #expect(PlayerChipFace.audio(trackName: nil).label == Strings.Item.audio)
        #expect(PlayerChipFace.subtitles(trackName: nil).label == Strings.Player.chipSubtitlesOff)
        #expect(!PlayerChipFace.subtitles(trackName: nil).isNoted)
        #expect(PlayerChipFace.subtitles(trackName: "English").isNoted)
        #expect(PlayerChipFace.playbackInfo(isOpen: true).isNoted)
        #expect(!PlayerChipFace.playbackInfo(isOpen: false).isNoted)
    }

    @Test func testTransportReadoutPrefersScanThenBurst() {
        let burst = PlayerTransportReadout.PressBurst(direction: 1, count: 1).adding(direction: 1)
        #expect(burst.count == 2)
        #expect(PlayerTransportReadout.readout(
            scan: nil, burst: burst, jumpSeconds: 10
        ) == .press(seconds: 10, count: 2, direction: 1))
        let start = ContinuousClock.now
        var scan = SeekScan(duration: 1_800, direction: -1, heldAt: start)
        scan.tick(at: start.advanced(by: .milliseconds(1_500)))
        #expect(scan.rate == 32)
        #expect(PlayerTransportReadout.readout(
            scan: scan, burst: burst, jumpSeconds: 10
        ) == .hold(rate: 32, direction: -1))
        #expect(PlayerTransportReadout.readout(
            scan: nil, burst: nil, jumpSeconds: 10
        ) == nil)
        #expect(PlayerTransportReadout.PressBurst(direction: 1, count: 3).adding(direction: -1)
            == PlayerTransportReadout.PressBurst(direction: -1, count: 1))
    }

    // MARK: Scrub preview

    @Test func testScrubPreviewUsesCardWidthAndFitsAspect() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 180)
        #expect(abs(size.width - 320) < 0.01)
        #expect(abs(size.height - 180) < 0.01)
    }

    @Test func testScrubPreviewClampsWideVideoHeight() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 100)
        #expect(abs(size.width - 320) < 0.01)
        #expect(abs(size.height - 320 * 9 / 21) < 0.01)
    }

    @Test func testScrubPreviewFallsBackToWideAspectWithoutHeight() {
        let size = ScrubPreview.previewSize(thumbnailWidth: 320, thumbnailHeight: 0)
        #expect(abs(size.width - 320) < 0.01)
        #expect(abs(size.height - 180) < 0.01)
    }

    // MARK: Skip segments

    @Test func testSkipResolverRecapWinsOverIntroThenChainsToIntro() {
        let recap = 0.0 ... 30.0
        let intro = 30.0 ... 90.0
        #expect(SkipSegmentResolver.active(recap: recap, intro: intro, commercials: [], time: 5)?.kind == .recap)
        #expect(SkipSegmentResolver.active(recap: recap, intro: intro, commercials: [], time: 40)?.kind == .intro)
    }

    @Test func testSkipResolverFloorsStartAndHidesBeforeEnd() {
        let intro = 0.0 ... 10.0
        #expect(SkipSegmentResolver.active(recap: nil, intro: intro, commercials: [], time: 0.4) == nil)
        #expect(SkipSegmentResolver.active(recap: nil, intro: intro, commercials: [], time: 0.5)?.kind == .intro)
        #expect(SkipSegmentResolver.active(recap: nil, intro: intro, commercials: [], time: 9.0) == nil)
        #expect(SkipSegmentResolver.active(recap: nil, intro: intro, commercials: [], time: 8.9)?.kind == .intro)
    }

    @Test func testSkipResolverIncludesCommercials() {
        let commercial = 120.0 ... 180.0
        let active = SkipSegmentResolver.active(recap: nil, intro: nil, commercials: [commercial], time: 130)
        #expect(active?.kind == .commercial)
        #expect(active?.startSeconds == 120)
        #expect(active?.endSeconds == 180)
    }

    // MARK: Track panel

    @Test func testTrackPanelTitles() {
        #expect(PlayerControlsOverlay.TrackPanel.audio.title == Strings.Player.audiotracks)
        #expect(PlayerControlsOverlay.TrackPanel.subtitles.title == Strings.Common.subtitles)
        #expect(PlayerControlsOverlay.TrackPanel.secondarySubtitles.title == Strings.Player.secondaryTracks)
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
            selectedSubtitleIndex: 3,
            secondarySubtitleCandidates: [subtitleStream(index: 2, language: "eng")]
        )
        let options = overlay.trackOptions(for: .subtitles)
        #expect(options.map(\.kind) == [.secondaryHeader, .track(nil), .track(2), .track(3), .searchOnline])
        #expect(options.map(\.title) == ["Secondary: Off", "Off", "eng", "Subtitle 3", "Search online..."])
        #expect(options.map(\.id) == [-2, -1, 2, 3, -4])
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
