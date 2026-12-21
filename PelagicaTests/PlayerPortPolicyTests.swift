import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Playback end estimate")
struct PlaybackEndEstimateTests {
    private let sample = Date(timeIntervalSince1970: 1_000)

    private func input(
        duration: TimeInterval = 1_000,
        remainingSeconds: TimeInterval = 600,
        scrubSeconds: TimeInterval? = nil,
        isPaused: Bool = false,
        rate: Double = 1,
        now: Date? = nil
    ) -> PlaybackEndEstimate.Input {
        PlaybackEndEstimate.Input(
            duration: duration,
            remainingSeconds: remainingSeconds,
            scrubSeconds: scrubSeconds,
            isPaused: isPaused,
            rate: rate,
            sampledAt: sample,
            now: now ?? sample
        )
    }

    @Test func playingCountsFromSampleDate() {
        let end = PlaybackEndEstimate.endDate(input(now: sample.addingTimeInterval(5)))
        #expect(end == sample.addingTimeInterval(600))
    }

    @Test func pausedCountsFromWallClock() {
        let now = sample.addingTimeInterval(120)
        let end = PlaybackEndEstimate.endDate(input(isPaused: true, now: now))
        #expect(end == now.addingTimeInterval(600))
    }

    @Test func scrubbingUsesScrubTarget() {
        let now = sample.addingTimeInterval(120)
        let end = PlaybackEndEstimate.endDate(input(scrubSeconds: 900, now: now))
        #expect(end == now.addingTimeInterval(100))
    }

    @Test func unknownDurationAndZeroRateHaveNoEstimate() {
        #expect(PlaybackEndEstimate.endDate(input(duration: 0)) == nil)
        #expect(PlaybackEndEstimate.endDate(input(rate: 0)) == nil)
    }

    @Test func negativeRemainingClampsToSampleInstant() {
        let end = PlaybackEndEstimate.endDate(input(duration: 100, remainingSeconds: -50))
        #expect(end == sample)
    }
}

@Suite("Playback buffer policy")
struct PlaybackBufferPolicyTests {
    @Test func fractionClampsAndHandlesZeroDuration() {
        #expect(PlaybackBufferPolicy.fraction(buffered: 25, duration: 100) == 0.25)
        #expect(PlaybackBufferPolicy.fraction(buffered: 150, duration: 100) == 1)
        #expect(PlaybackBufferPolicy.fraction(buffered: -5, duration: 100) == 0)
        #expect(PlaybackBufferPolicy.fraction(buffered: 25, duration: 0) == 0)
        #expect(PlaybackBufferPolicy.fraction(buffered: 25, duration: -10) == 0)
    }
}

@Suite("Next episode policy")
struct NextEpisodePolicyTests {
    private let runtime: TimeInterval = 1_800
    private let marker: ClosedRange<TimeInterval> = 1_740...1_795

    @Test func promptOpensAtMarkerOrThirtySecondsLeft() {
        #expect(!NextEpisodePolicy.showsPrompt(remaining: 61, runtime: runtime, outroRange: marker))
        #expect(NextEpisodePolicy.showsPrompt(remaining: 60, runtime: runtime, outroRange: marker))
        #expect(!NextEpisodePolicy.showsPrompt(remaining: 31, runtime: runtime, outroRange: nil))
        #expect(NextEpisodePolicy.showsPrompt(remaining: 30, runtime: runtime, outroRange: nil))
        #expect(NextEpisodePolicy.showsPrompt(remaining: 5, runtime: nil, outroRange: nil))
    }

    @Test func creditsMarkerFilterIgnoresMidFileOutro() {
        let midFile: ClosedRange<TimeInterval> = 600...900
        #expect(!NextEpisodePolicy.isValidOutroMarker(midFile, runtime: runtime))
        #expect(NextEpisodePolicy.isValidOutroMarker(marker, runtime: runtime))
        #expect(!NextEpisodePolicy.isValidOutroMarker(marker, runtime: nil))
        #expect(NextEpisodePolicy.promptThreshold(runtime: runtime, outroRange: midFile) == 30)
        #expect(NextEpisodePolicy.promptThreshold(runtime: runtime, outroRange: marker) == 60)
    }

    @Test func markerCountdownStartsAtPromptAndCapsToRemainingTime() {
        let start = NextEpisodePolicy.countdown(remaining: 60, runtime: runtime, outroRange: marker)
        #expect(start == NextEpisodeCountdown(remaining: 10, total: 10))
        let mid = NextEpisodePolicy.countdown(remaining: 55, runtime: runtime, outroRange: marker)
        #expect(mid == NextEpisodeCountdown(remaining: 5, total: 10))
        let done = NextEpisodePolicy.countdown(remaining: 50, runtime: runtime, outroRange: marker)
        #expect(done == NextEpisodeCountdown(remaining: 0, total: 10))

        let shortMarker: ClosedRange<TimeInterval> = 1_796...1_799
        let capped = NextEpisodePolicy.countdown(remaining: 4, runtime: runtime, outroRange: shortMarker)
        #expect(capped == NextEpisodeCountdown(remaining: 4, total: 4))
    }

    @Test func withoutMarkerRingWaitsForLastTenSeconds() {
        #expect(NextEpisodePolicy.countdown(remaining: 30, runtime: runtime, outroRange: nil) == nil)
        #expect(NextEpisodePolicy.countdown(remaining: 10, runtime: runtime, outroRange: nil)
            == NextEpisodeCountdown(remaining: 10, total: 10))
        #expect(NextEpisodePolicy.countdown(remaining: 4, runtime: runtime, outroRange: nil)
            == NextEpisodeCountdown(remaining: 4, total: 10))
        #expect(NextEpisodePolicy.countdown(remaining: 4, runtime: runtime, outroRange: nil)
            == NextEpisodeCountdown(remaining: 4, total: 10))
        let midFile: ClosedRange<TimeInterval> = 600...900
        #expect(NextEpisodePolicy.countdown(remaining: 25, runtime: runtime, outroRange: midFile) == nil)
    }

    @Test func autoAdvanceUsesMarkerCountdownOrEndOfMedia() {
        #expect(!NextEpisodePolicy.shouldAutoAdvance(remaining: 51, runtime: runtime, outroRange: marker))
        #expect(NextEpisodePolicy.shouldAutoAdvance(remaining: 50, runtime: runtime, outroRange: marker))
        #expect(!NextEpisodePolicy.shouldAutoAdvance(remaining: 1, runtime: runtime, outroRange: nil))
        #expect(NextEpisodePolicy.shouldAutoAdvance(remaining: 0, runtime: runtime, outroRange: nil))
        let shortMarker: ClosedRange<TimeInterval> = 1_796...1_799
        #expect(!NextEpisodePolicy.shouldAutoAdvance(remaining: 1, runtime: runtime, outroRange: shortMarker))
        #expect(NextEpisodePolicy.shouldAutoAdvance(remaining: 0, runtime: runtime, outroRange: shortMarker))
    }

    @Test func ringTargetDepletesAndClamps() {
        #expect(NextEpisodeCountdown.ringTarget(remaining: 10, total: 10) == 1)
        #expect(NextEpisodeCountdown.ringTarget(remaining: 5, total: 10) == 0.5)
        #expect(NextEpisodeCountdown.ringTarget(remaining: -1, total: 10) == 0)
        #expect(NextEpisodeCountdown.ringTarget(remaining: 20, total: 10) == 1)
        #expect(NextEpisodeCountdown.ringTarget(remaining: 5, total: 0) == 0)
    }
}

@Suite("Player title lines")
struct PlayerTitleLinesTests {
    @Test func episodeUsesSeriesAndEpisodeLine() {
        let episode = BaseItemDto(
            id: "ep-1",
            indexNumber: 2,
            name: "Episode Two",
            parentIndexNumber: 1,
            seriesName: "Series",
            type: .episode
        )
        let lines = PlayerTitleLines.make(for: episode)
        #expect(lines.header == "Series")
        #expect(lines.subtitle == "S1:E2 Episode Two")
    }

    @Test func movieUsesNameAndYear() {
        let movie = BaseItemDto(id: "movie-1", name: "Movie", productionYear: 2020, type: .movie)
        let lines = PlayerTitleLines.make(for: movie)
        #expect(lines.header == "Movie")
        #expect(lines.subtitle == "2020")
    }

    @Test func movieWithoutYearHasNoSubtitle() {
        let movie = BaseItemDto(id: "movie-2", name: "Movie", type: .movie)
        #expect(PlayerTitleLines.make(for: movie).subtitle == nil)
    }
}
