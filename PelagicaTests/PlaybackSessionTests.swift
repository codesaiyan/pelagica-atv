import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct PlaybackSessionTests {
    private func subtitleStream(index: Int, text: Bool? = true, external: Bool? = nil) -> MediaStream {
        MediaStream(
            index: index,
            isExternal: external,
            isTextSubtitleStream: text,
            title: "Track \(index)",
            type: .subtitle
        )
    }

    @Test func testTitleAndSubtitleForMovieAndEpisode() {
        let movie = PlaybackSession(item: BaseItemDto(id: "movie-1", name: "Movie", type: .movie))
        #expect(movie.title == "Movie")
        #expect(movie.subtitle == nil)

        let episodeItem = BaseItemDto(
            id: "ep-1",
            indexNumber: 2,
            name: "Episode Two",
            parentIndexNumber: 1,
            seriesName: "Series",
            type: .episode
        )
        let episode = PlaybackSession(item: episodeItem)
        #expect(episode.title == "Series")
        #expect(episode.subtitle == "S1:E2 Episode Two")
    }

    @Test func testQueueAdvancesAndSkipsCurrentItem() {
        let first = BaseItemDto(id: "first", name: "First", type: .movie)
        let second = BaseItemDto(id: "second", name: "Second", type: .movie)
        let third = BaseItemDto(id: "third", name: "Third", type: .movie)
        let session = PlaybackSession(item: second, queue: [first, second, third], queueIndex: 0)
        #expect(session.nextQueuedItem()?.id == "third")
        #expect(session.queueIndex == 2)
        #expect(session.nextQueuedItem() == nil)
    }

    @Test func testQueuePolicyFindsNextDifferentItem() {
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        let third = BaseItemDto(id: "third", type: .movie)
        #expect(PlaybackQueuePolicy.nextIndex(queue: [first, second, third], after: 0, currentItemID: "second") == 2)
        #expect(PlaybackQueuePolicy.nextIndex(queue: [first, second], after: 0, currentItemID: "second") == nil)
        #expect(PlaybackQueuePolicy.nextIndex(queue: [first], after: 5, currentItemID: "first") == nil)
    }

    @Test func testStopPositionUsesLastReportAtZeroAndClampsToOutroEnd() {
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 0,
                lastReported: 120,
                outroRange: nil,
                runtime: 1800
            ) == 120
        )
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1720,
                lastReported: 1600,
                outroRange: 1700...1750,
                runtime: 1800
            ) == 1800
        )
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1720,
                lastReported: 1600,
                outroRange: 1700...1900,
                runtime: 1800
            ) == 1900
        )
    }

    @Test func testFetchNextItemUsesQueueOrReturnsNilWithoutClient() async {
        let queued = BaseItemDto(id: "queued", type: .movie)
        let item = BaseItemDto(id: "current", type: .movie)
        let session = PlaybackSession(item: item, queue: [item, queued], queueIndex: 0)
        let next = await session.fetchNextItem()
        #expect(next?.id == "queued")

        let empty = PlaybackSession(item: item)
        let fetched = await empty.fetchNextItem()
        #expect(fetched == nil)
    }

    @Test func testBurnInOnlyForImageSubtitles() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        #expect(!session.requiresBurnIn(subtitleStream(index: 1, text: true)))
        #expect(session.requiresBurnIn(subtitleStream(index: 2, text: false)))
        #expect(!session.requiresBurnIn(subtitleStream(index: 3, text: nil)))
    }

    @Test func testSubtitleSelectionAndExternalURL() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        if case .off = session.subtitleSelection(for: nil) {
        } else {
            Issue.record("Expected off for nil stream")
        }

        let stream = subtitleStream(index: 1)
        session.burnedInSubtitleStreamIndex = 1
        if case .off = session.subtitleSelection(for: stream) {
        } else {
            Issue.record("Expected off for burned-in stream")
        }

        session.burnedInSubtitleStreamIndex = nil
        if case .embedded(let selected) = session.subtitleSelection(for: stream) {
            #expect(selected.index == 1)
        } else {
            Issue.record("Expected embedded subtitle")
        }

        #expect(session.externalSubtitleURL(for: stream) == nil)
    }

    @Test func testPlaybackInfoDetails() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        #expect(session.playbackInfo == nil)

        let video = MediaStream(index: 0, title: "Video", type: .video)
        let audio = MediaStream(index: 1, language: "eng", title: "Audio", type: .audio)
        let subtitle = subtitleStream(index: 2)
        session.currentMediaSource = MediaSourceInfo(
            id: "ms-1",
            mediaStreams: [video, audio, subtitle],
            transcodingURL: "/Videos/1/ms-1/main.m3u8?TranscodeReasons=VideoCodecNotSupported"
        )
        session.audioStreams = [audio]
        session.subtitleStreams = [subtitle]
        session.selectedAudioStreamIndex = 1
        session.selectedSubtitleStreamIndex = 2
        session.playMethod = .transcode
        session.currentPlaySessionID = "session-1"

        let details = session.playbackInfo
        #expect(details?.playMethod == .transcode)
        #expect(details?.mediaSource.id == "ms-1")
        #expect(details?.playSessionID == "session-1")
        #expect(details?.videoStream?.index == 0)
        #expect(details?.audioStream?.index == 1)
        #expect(details?.subtitleStream?.index == 2)
        #expect(details?.isSubtitleBurnedIn == false)
        #expect(details?.transcodeReasons == ["VideoCodecNotSupported"])
        #expect(session.isTranscoded)

        session.burnedInSubtitleStreamIndex = 2
        #expect(session.playbackInfo?.isSubtitleBurnedIn == true)
    }

    @Test func testPlaybackFailureFallback() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        session.playMethod = .transcode
        session.handlePlaybackFailed()
        #expect(session.didFailToResolve)
        #expect(!session.didFallBackToTranscode)

        let direct = PlaybackSession(item: BaseItemDto(id: "movie-2", type: .movie))
        direct.didFallBackToTranscode = true
        direct.handlePlaybackFailed()
        #expect(direct.didFailToResolve)
    }

    @Test func testCloseMarksFinished() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        #expect(!session.isFinished)
        session.close()
        #expect(session.isFinished)
    }
}
