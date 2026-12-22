import AetherEngine
import Foundation
import JellyfinAPI
import SwiftUI
import Testing
@testable import Pelagica

@Suite("Secondary subtitles")
struct SecondarySubtitleTests {
    private func stream(
        index: Int,
        language: String? = nil,
        codec: String? = "srt",
        title: String? = nil,
        displayTitle: String? = nil,
        external: Bool? = nil,
        forced: Bool? = nil,
        text: Bool? = true
    ) -> MediaStream {
        MediaStream(
            codec: codec,
            displayTitle: displayTitle,
            index: index,
            isExternal: external,
            isForced: forced,
            isTextSubtitleStream: text,
            language: language,
            title: title,
            type: .subtitle
        )
    }

    // MARK: Candidates

    @Test func candidatesExcludePrimaryAndBitmap() {
        let streams = [
            stream(index: 1, language: "eng", codec: "srt"),
            stream(index: 2, language: "eng", codec: "hdmv_pgs_subtitle", text: false),
            stream(index: 3, language: "spa", codec: "subrip"),
            stream(index: 4, language: "fre", codec: "dvbsub", text: false),
            stream(index: 5, language: "ger", codec: "ass", text: true)
        ]
        #expect(SubtitleStreamMapping.isBitmap(streams[1]))
        #expect(SubtitleStreamMapping.isBitmap(streams[3]))
        #expect(!SubtitleStreamMapping.isBitmap(streams[0]))

        let candidates = SubtitleStreamMapping.candidates(streams: streams, primaryIndex: 1)
        #expect(candidates.map(\.index) == [3, 5])

        let all = SubtitleStreamMapping.candidates(streams: streams, primaryIndex: nil)
        #expect(all.map(\.index) == [1, 3, 5])
    }

    @Test func candidatesExcludeTextStreamMarkedBitmapByCodec() {
        let streams = [
            stream(index: 1, codec: "PGSSUB", text: true),
            stream(index: 2, codec: "srt", text: false)
        ]
        #expect(SubtitleStreamMapping.candidates(streams: streams, primaryIndex: nil).isEmpty)
    }

    // MARK: Conflict

    @Test func resolvedSecondaryRejectsPrimaryAndBitmap() {
        let streams = [
            stream(index: 1, language: "eng"),
            stream(index: 2, language: "spa"),
            stream(index: 3, codec: "pgssub", text: false)
        ]
        #expect(SubtitleStreamMapping.resolvedSecondary(selected: 2, streams: streams, primaryIndex: 1) == 2)
        #expect(SubtitleStreamMapping.resolvedSecondary(selected: 1, streams: streams, primaryIndex: 1) == nil)
        #expect(SubtitleStreamMapping.resolvedSecondary(selected: 3, streams: streams, primaryIndex: 1) == nil)
        #expect(SubtitleStreamMapping.resolvedSecondary(selected: 9, streams: streams, primaryIndex: 1) == nil)
        #expect(SubtitleStreamMapping.resolvedSecondary(selected: nil, streams: streams, primaryIndex: 1) == nil)
    }

    // MARK: Signature remap

    @Test func remapFollowsSignatureWhenTracksRenumber() {
        let old = [
            stream(index: 1, language: "eng", codec: "pgssub", text: false),
            stream(index: 3, language: "eng", codec: "srt", title: "English"),
            stream(index: 4, language: "spa", codec: "srt", title: "Spanish")
        ]
        let new = [
            stream(index: 1, language: "eng", codec: "pgssub", text: false),
            stream(index: 2, language: "eng", codec: "SRT", title: "English"),
            stream(index: 5, language: "spa", codec: "srt", title: "Spanish")
        ]
        #expect(SubtitleStreamMapping.remappedIndex(3, old: old, new: new) == 2)
        #expect(SubtitleStreamMapping.remappedIndex(4, old: old, new: new) == 5)
        #expect(SubtitleStreamMapping.remappedIndex(1, old: old, new: new) == 1)
        #expect(SubtitleStreamMapping.remappedIndex(99, old: old, new: new) == nil)
        #expect(SubtitleStreamMapping.remappedIndex(nil, old: old, new: new) == nil)
    }

    @Test func remapKeepsDuplicateOccurrenceOrder() {
        let old = [
            stream(index: 2, language: "eng", codec: "srt", external: false),
            stream(index: 5, language: "eng", codec: "srt", external: true)
        ]
        let new = [
            stream(index: 3, language: "eng", codec: "srt", external: false),
            stream(index: 7, language: "eng", codec: "srt", external: true)
        ]
        #expect(SubtitleStreamMapping.remappedIndex(2, old: old, new: new) == 3)
        #expect(SubtitleStreamMapping.remappedIndex(5, old: old, new: new) == 7)
        let missing = [stream(index: 3, language: "eng", codec: "srt", external: false)]
        #expect(SubtitleStreamMapping.remappedIndex(5, old: old, new: missing) == nil)
    }

    // MARK: Cue selection

    @Test func activeCuesSelectOnlyCurrentSecondaryCues() {
        let cues = [
            SubtitleCue(id: 1, startTime: 0, endTime: 4, body: .text("Earlier")),
            SubtitleCue(id: 2, startTime: 3, endTime: 8, body: .text("Now")),
            SubtitleCue(id: 3, startTime: 7, endTime: 9, body: .text("Later"))
        ]
        let maxSpan = SubtitleCuePolicy.maxSpan(in: cues, startTime: \.startTime, endTime: \.endTime)
        let active = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 7.5,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(active.map(\.id) == [2, 3])
        #expect(active.compactMap(\.text) == ["Now", "Later"])
        #expect(SubtitleCuePolicy.activeCues(
            in: cues,
            at: 20,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        ).isEmpty)
    }

    // MARK: Track menu

    @MainActor
    private func makeOverlay(
        subtitleStreams: [MediaStream],
        selectedSubtitleIndex: Int? = nil,
        secondarySubtitleCandidates: [MediaStream] = [],
        selectedSecondarySubtitleIndex: Int? = nil,
        supportsSubtitleSearch: Bool = true,
        onPresentSubtitleSearch: @escaping () -> Void = {},
        onRequestSubtitleDelete: @escaping (Int) -> Void = { _ in }
    ) -> PlayerControlsOverlay {
        PlayerControlsOverlay(
            controller: PlayerEngineController(),
            title: "Title",
            subtitle: nil,
            overview: nil,
            audioStreams: [],
            selectedAudioIndex: nil,
            subtitleStreams: subtitleStreams,
            selectedSubtitleIndex: selectedSubtitleIndex,
            supportsSubtitleSearch: supportsSubtitleSearch,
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
            onPresentSubtitleSearch: onPresentSubtitleSearch,
            onDismissSubtitleSearch: {},
            onSelectSubtitleSearchLanguage: { _ in },
            onDownloadRemoteSubtitle: { _ in },
            onRetrySubtitleDownload: {},
            onRequestSubtitleDelete: onRequestSubtitleDelete,
            onConfirmSubtitleDelete: {},
            onDismissSubtitleDelete: {},
            onPlayNextEpisode: {},
            onCancelNextEpisode: {},
            onClose: {}
        )
    }

    @MainActor
    @Test func subtitlePanelPinsSecondaryHeaderAndSubmenu() {
        let english = stream(index: 1, language: "eng", title: "English", displayTitle: "English")
        let spanish = stream(index: 2, language: "spa", title: "Spanish", displayTitle: "Spanish")
        let overlay = makeOverlay(
            subtitleStreams: [english, spanish],
            selectedSubtitleIndex: 1,
            secondarySubtitleCandidates: [spanish],
            selectedSecondarySubtitleIndex: 2
        )
        let primaryOptions = overlay.trackOptions(for: .subtitles)
        #expect(primaryOptions.map(\.kind) == [.secondaryHeader, .track(nil), .track(1), .track(2), .searchOnline])
        #expect(primaryOptions.first?.title == "Secondary: Spanish")

        let secondaryOptions = overlay.trackOptions(for: .secondarySubtitles)
        #expect(secondaryOptions.map(\.kind) == [.back, .track(nil), .track(2)])
        #expect(secondaryOptions.map(\.title) == ["Back", "Off", "Spanish"])
        #expect(overlay.selectedIndex(for: .secondarySubtitles) == 2)
        #expect(overlay.initialRow(for: .secondarySubtitles) == 2)
    }

    @MainActor
    @Test func subtitlePanelHidesSecondaryHeaderWhenNoneAvailable() {
        let english = stream(index: 1, language: "eng", title: "English")
        let overlay = makeOverlay(subtitleStreams: [english], selectedSubtitleIndex: 1)
        #expect(overlay.trackOptions(for: .subtitles).map(\.kind) == [.track(nil), .track(1), .searchOnline])
        #expect(overlay.secondaryMenuLabel == "Secondary: Off")
        #expect(overlay.initialRow(for: .secondarySubtitles) == nil)
    }

    // MARK: Delete hints and online search row

    @MainActor
    @Test func subtitlePanelMarksExternalRowsAndSearchFooter() {
        let embedded = stream(index: 1, language: "eng", title: "English", external: false)
        let external = stream(index: 2, language: "spa", title: "Spanish", external: true)
        let overlay = makeOverlay(subtitleStreams: [embedded, external])
        let options = overlay.trackOptions(for: .subtitles)
        #expect(options.map(\.kind) == [.track(nil), .track(1), .track(2), .searchOnline])
        #expect(options[1].hint == nil)
        #expect(!options[1].isExternal)
        #expect(options[2].hint == "Hold to delete")
        #expect(options[2].isExternal)
        #expect(options[3].title == "Search online...")
        #expect(options[3].isPinnedFooter)
        #expect(options[3].separatorAbove)
    }

    @MainActor
    @Test func subtitlePanelOmitsSearchFooterAndChipWithoutSearch() {
        let overlay = makeOverlay(subtitleStreams: [], supportsSubtitleSearch: false)
        #expect(overlay.trackOptions(for: .subtitles).map(\.kind) == [.track(nil)])
        #expect(!overlay.chipVisibility().subtitles)

        let withSearch = makeOverlay(subtitleStreams: [], supportsSubtitleSearch: true)
        #expect(withSearch.chipVisibility().subtitles)
    }

    @MainActor
    @Test func selectingSearchOnlinePresentsSearch() {
        var presented = false
        let overlay = makeOverlay(subtitleStreams: [], onPresentSubtitleSearch: { presented = true })
        let option = overlay.trackOptions(for: .subtitles).last!
        #expect(option.kind == .searchOnline)
        overlay.select(option, in: .subtitles)
        #expect(presented)
    }

    @MainActor
    @Test func holdingExternalRowRequestsDeletion() {
        var deletedIndex: Int?
        let embedded = stream(index: 1, language: "eng", title: "English", external: false)
        let external = stream(index: 2, language: "spa", title: "Spanish", external: true)
        let overlay = makeOverlay(
            subtitleStreams: [embedded, external],
            onRequestSubtitleDelete: { deletedIndex = $0 }
        )
        let options = overlay.trackOptions(for: .subtitles)
        overlay.requestSubtitleDeletion(options[1])
        #expect(deletedIndex == nil)
        overlay.requestSubtitleDeletion(options[2])
        #expect(deletedIndex == 2)
    }
}
