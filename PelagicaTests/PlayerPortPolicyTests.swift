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

    @Test func zeroOrInvalidRemainingHasNoEstimate() {
        #expect(PlaybackEndEstimate.endDate(input(remainingSeconds: 0)) == nil)
        #expect(PlaybackEndEstimate.endDate(input(remainingSeconds: -50)) == nil)
        #expect(PlaybackEndEstimate.endDate(input(remainingSeconds: .nan)) == nil)
        #expect(PlaybackEndEstimate.endDate(input(scrubSeconds: 1_000)) == nil)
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
    @Test func creditsInTheMiddleAreNotTheEnd() {
        let mid: ClosedRange<TimeInterval> = 1_260...1_320
        #expect(NextEpisodePolicy.endCredits(mid, runtime: 2_640) == nil)
    }

    @Test func creditsThatEndTheFileStay() {
        let end: ClosedRange<TimeInterval> = 2_580...2_640
        #expect(NextEpisodePolicy.endCredits(end, runtime: 2_640) == end)
    }

    @Test func postCreditsSceneFitsTheAllowance() {
        let episode: ClosedRange<TimeInterval> = 2_300...2_340
        #expect(NextEpisodePolicy.endCredits(episode, runtime: 2_640) == episode)
        let film: ClosedRange<TimeInterval> = 6_600...6_900
        #expect(NextEpisodePolicy.endCredits(film, runtime: 7_600) == film)
        #expect(NextEpisodePolicy.endCredits(film, runtime: 7_800) == nil)
        #expect(NextEpisodePolicy.creditsTailAllowance(runtime: 2_640) == 300)
        #expect(NextEpisodePolicy.creditsTailAllowance(runtime: 7_600) == 760)
    }

    @Test func withoutRuntimeTheMarkerStands() {
        let mid: ClosedRange<TimeInterval> = 1_260...1_320
        #expect(NextEpisodePolicy.endCredits(mid, runtime: nil) == mid)
        #expect(NextEpisodePolicy.endCredits(nil, runtime: 2_640) == nil)
    }

    @Test func promptOpensAtMarkerOrStrictlyUnderThirtySecondsLeft() {
        #expect(!NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: nil, sourceTime: 100, remainingSeconds: 45))
        #expect(NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: nil, sourceTime: 100, remainingSeconds: 25))
        #expect(!NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: nil, sourceTime: 100, remainingSeconds: 30))
        #expect(!NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: 1_200, sourceTime: 1_199, remainingSeconds: 200))
        #expect(NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: 1_200, sourceTime: 1_200, remainingSeconds: 200))
        #expect(!NextEpisodePolicy.isInsideTriggerWindow(
            outroStartSeconds: 1_200, sourceTime: 1_100, remainingSeconds: 10))
    }

    @Test func countdownStartsAtOutroOrWaitsForTheEnd() {
        #expect(NextEpisodePolicy.effectiveAnchor(preferred: .outro, hasOutroMarker: false) == .end)
        #expect(NextEpisodePolicy.effectiveAnchor(preferred: .outro, hasOutroMarker: true) == .outro)
        #expect(NextEpisodePolicy.countdownStart(anchor: .outro, lengthSeconds: 10, remainingSeconds: 60) == 10)
        #expect(NextEpisodePolicy.countdownStart(anchor: .outro, lengthSeconds: 10, remainingSeconds: 4) == 4)
        #expect(NextEpisodePolicy.countdownStart(anchor: .end, lengthSeconds: 10, remainingSeconds: 30) == nil)
        #expect(NextEpisodePolicy.countdownStart(anchor: .end, lengthSeconds: 10, remainingSeconds: 10) == 10)
        #expect(NextEpisodePolicy.countdownStart(anchor: .end, lengthSeconds: 10, remainingSeconds: 4.2) == 5)
        #expect(NextEpisodePolicy.countdownStart(anchor: .end, lengthSeconds: 0, remainingSeconds: 4) == nil)
        #expect(NextEpisodePolicy.countdownStart(anchor: .end, lengthSeconds: 10, remainingSeconds: 0) == nil)
    }

    @Test func warmLeadIsTwoMinutesOnBothAnchors() {
        #expect(!NextEpisodePolicy.shouldWarmSuccessor(
            outroStartSeconds: nil, sourceTime: 1_000, remainingSeconds: 130))
        #expect(NextEpisodePolicy.shouldWarmSuccessor(
            outroStartSeconds: nil, sourceTime: 1_000, remainingSeconds: 110))
        #expect(!NextEpisodePolicy.shouldWarmSuccessor(
            outroStartSeconds: 1_200, sourceTime: 1_079, remainingSeconds: 500))
        #expect(NextEpisodePolicy.shouldWarmSuccessor(
            outroStartSeconds: 1_200, sourceTime: 1_080, remainingSeconds: 500))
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
