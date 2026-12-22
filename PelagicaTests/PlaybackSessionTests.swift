import Clocks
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

        let movieWithYear = PlaybackSession(item: BaseItemDto(
            id: "movie-2", name: "Movie", productionYear: 2020, type: .movie
        ))
        #expect(movieWithYear.title == "Movie")
        #expect(movieWithYear.subtitle == "2020")
    }

    @Test func testQueueResolvesThenAdvancesAndSkipsCurrentItem() {
        let first = BaseItemDto(id: "first", name: "First", type: .movie)
        let second = BaseItemDto(id: "second", name: "Second", type: .movie)
        let third = BaseItemDto(id: "third", name: "Third", type: .movie)
        let session = PlaybackSession(item: second, queue: [first, second, third], queueIndex: 0)
        session.resolveNextItem()
        #expect(session.nextItem?.id == "third")
        #expect(session.queueIndex == 0)
        session.advanceToNextItem()
        #expect(session.currentItem.id == "third")
        #expect(session.queueIndex == 2)
        #expect(session.nextItem == nil)
    }

    @Test func testResolveNextItemUsesQueueOrStaysNilWithoutSuccessor() {
        let queued = BaseItemDto(id: "queued", type: .movie)
        let item = BaseItemDto(id: "current", type: .movie)
        let session = PlaybackSession(item: item, queue: [item, queued], queueIndex: 0)
        session.resolveNextItem()
        #expect(session.nextItem?.id == "queued")

        let empty = PlaybackSession(item: item)
        empty.resolveNextItem()
        #expect(empty.nextItem == nil)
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

    @Test func testTimeTickSkipsNextEpisodeWorkWithoutSuccessor() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie", type: .movie))
        session.isLoaded = true
        session.activeItemID = "movie"
        session.controller.hasStartedPlayback = true
        session.hasResolvedNextItem = true
        session.lastPlaybackTimeForNextEpisode = 42
        session.handleTimeTick(50)
        #expect(session.lastPlaybackTimeForNextEpisode == 42)

        session.nextItem = BaseItemDto(id: "next", type: .movie)
        session.handleTimeTick(55)
        #expect(session.lastPlaybackTimeForNextEpisode == 55)
    }

    @Test func testCloseMarksFinished() {
        let session = PlaybackSession(item: BaseItemDto(id: "movie-1", type: .movie))
        #expect(!session.isFinished)
        session.close()
        #expect(session.isFinished)
    }

    @Test func testNextEpisodeCountdownUsesClockThenAdvances() async {
        let clock = TestClock()
        let current = BaseItemDto(id: "ep-1", type: .episode)
        let next = BaseItemDto(id: "ep-2", type: .episode)
        let session = PlaybackSession(
            item: current,
            queue: [current, next],
            queueIndex: 0,
            clock: clock
        )
        session.resolveNextItem()
        #expect(session.nextItem?.id == "ep-2")
        session.startNextEpisodeCountdown(from: 2)
        try? await Task.sleep(for: .milliseconds(10))
        #expect(session.nextEpisodeCountdownRemaining == 2)

        await clock.advance(by: .milliseconds(999))
        await Task.yield()
        #expect(session.nextEpisodeCountdownRemaining == 2)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { session.nextEpisodeCountdownRemaining == 1 })

        try? await Task.sleep(for: .milliseconds(20))
        await clock.advance(by: .seconds(1))
        #expect(await eventually { session.currentItem.id == "ep-2" })
        #expect(session.nextEpisodeCountdownTask == nil)
        #expect(!session.isNextEpisodeCountdownActive)
    }

    @Test func testNextEpisodeCountdownStopsOnCancel() async {
        let clock = TestClock()
        let current = BaseItemDto(id: "ep-1", type: .episode)
        let next = BaseItemDto(id: "ep-2", type: .episode)
        let session = PlaybackSession(
            item: current,
            queue: [current, next],
            queueIndex: 0,
            clock: clock
        )
        session.resolveNextItem()
        session.startNextEpisodeCountdown(from: 2)
        try? await Task.sleep(for: .milliseconds(10))
        session.cancelNextEpisode()
        await clock.advance(by: .seconds(3))
        await Task.yield()
        #expect(session.currentItem.id == "ep-1")
        #expect(session.nextEpisodeCountdownTask == nil)
        #expect(!session.isNextEpisodeCountdownActive)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
