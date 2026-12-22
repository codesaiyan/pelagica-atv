import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Playback progress policy")
struct PlaybackProgressPolicyTests {
    @Test func reportDueUsesFirstAndIntervalThresholds() {
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 0, lastReported: 0))
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 1.9, lastReported: 0))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 2, lastReported: 0))
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 11.9, lastReported: 2))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 12, lastReported: 2))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 30, lastReported: 20))
    }

    @Test func reportDueIgnoresClockRollbackAndNegativeTime() {
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: -1, lastReported: 0))
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 5, lastReported: 20))
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 20, lastReported: 20))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 22, lastReported: 12))
    }
}

@Suite("Playback queue policy")
struct PlaybackQueuePolicyTests {
    @Test func nextIndexReturnsNilForEmptyOrEndOfQueue() {
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        #expect(PlaybackQueuePolicy.nextIndex(queue: [], after: 0, currentItemID: nil) == nil)
        #expect(PlaybackQueuePolicy.nextIndex(queue: [first], after: 0, currentItemID: "first") == nil)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second],
            after: 1,
            currentItemID: "second"
        ) == nil)
    }

    @Test func nextItemReturnsTheNextQueueEntry() {
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        #expect(PlaybackQueuePolicy.nextItem(
            queue: [first, second],
            after: 0,
            currentItemID: "first"
        )?.id == "second")
        #expect(PlaybackQueuePolicy.nextItem(
            queue: [first],
            after: 0,
            currentItemID: "first"
        ) == nil)
    }

    @Test func nextIndexSkipsDuplicateIDsAndKeepsOrder() {
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        let third = BaseItemDto(id: "third", type: .movie)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second, third],
            after: 0,
            currentItemID: "second"
        ) == 2)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second, second],
            after: 0,
            currentItemID: "second"
        ) == nil)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second],
            after: -1,
            currentItemID: "first"
        ) == 1)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second],
            after: 0,
            currentItemID: nil
        ) == 1)
        #expect(PlaybackQueuePolicy.nextIndex(
            queue: [first, second],
            after: 5,
            currentItemID: "first"
        ) == nil)
    }

    @Test func warmConditionOnlyForEpisodeNearTheEnd() {
        #expect(PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: 1800,
            seconds: 1710
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: 1800,
            seconds: 1709
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: true,
            hasWarmed: false,
            isEpisode: true,
            runtime: 1800,
            seconds: 1750
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: true,
            isEpisode: true,
            runtime: 1800,
            seconds: 1750
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: false,
            runtime: 1800,
            seconds: 1750
        ))
    }

    @Test func warmConditionRejectsMissingOrInvalidRuntime() {
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: nil,
            seconds: 1750
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: 0,
            seconds: 1750
        ))
        #expect(!PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: -10,
            seconds: 1750
        ))
        #expect(PlaybackQueuePolicy.shouldWarmNextEpisode(
            isWarming: false,
            hasWarmed: false,
            isEpisode: true,
            runtime: 120,
            seconds: 120
        ))
    }

    @Test func stopPositionUsesLastReportAtZeroAndClampsToOutroEnd() {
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
                seconds: -5,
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
                runtime: nil
            ) == 1900
        )
    }

    @Test func stopPositionKeepsRangeBoundsAndOutsidePositions() {
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1699,
                lastReported: 1600,
                outroRange: 1700...1900,
                runtime: 1800
            ) == 1699
        )
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1700,
                lastReported: 1600,
                outroRange: 1700...1900,
                runtime: 1800
            ) == 1900
        )
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1900,
                lastReported: 1600,
                outroRange: 1700...1900,
                runtime: 1800
            ) == 1900
        )
        #expect(
            PlaybackQueuePolicy.stopPosition(
                seconds: 1901,
                lastReported: 1600,
                outroRange: 1700...1900,
                runtime: 1800
            ) == 1901
        )
    }
}

@Suite("Playback scrub policy")
struct PlaybackScrubPolicyTests {
    @Test func seekTargetClampsToTimelineBounds() {
        #expect(PlaybackScrubPolicy.seekTarget(seconds: -5, duration: 100) == 0)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 0, duration: 100) == 0)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 25, duration: 100) == 25)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 100, duration: 100) == 99)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 150, duration: 100) == 99)
    }

    @Test func seekTargetWithoutDurationStillClampsNegatives() {
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 25, duration: 0) == 25)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: 25, duration: -10) == 25)
        #expect(PlaybackScrubPolicy.seekTarget(seconds: -5, duration: 0) == 0)
    }

    @Test func shouldReportUsesWholeSecondDeltaInEitherDirection() {
        #expect(PlaybackScrubPolicy.shouldReport(seconds: 11, lastReported: 10))
        #expect(PlaybackScrubPolicy.shouldReport(seconds: 9, lastReported: 10))
        #expect(!PlaybackScrubPolicy.shouldReport(seconds: 10.5, lastReported: 10))
        #expect(!PlaybackScrubPolicy.shouldReport(seconds: 10, lastReported: 10))
        #expect(!PlaybackScrubPolicy.shouldReport(seconds: 9.5, lastReported: 10))
    }
}

@Suite("Subtitle cue policy")
struct SubtitleCuePolicyTests {
    private struct Cue {
        let id: Int
        let startTime: TimeInterval
        let endTime: TimeInterval
    }

    @Test func maxSpanHandlesEmptyAndInvalidSpans() {
        #expect(SubtitleCuePolicy.maxSpan(
            in: [Cue](),
            startTime: \.startTime,
            endTime: \.endTime
        ) == 0)
        #expect(SubtitleCuePolicy.maxSpan(
            in: [Cue(id: 1, startTime: 5, endTime: 4)],
            startTime: \.startTime,
            endTime: \.endTime
        ) == 0)
    }

    @Test func activeCuesFindOverlapsInTrackOrder() {
        let cues = [
            Cue(id: 1, startTime: 0, endTime: 5),
            Cue(id: 2, startTime: 4, endTime: 8),
            Cue(id: 3, startTime: 7, endTime: 10),
            Cue(id: 4, startTime: 20, endTime: 22)
        ]
        let maxSpan = SubtitleCuePolicy.maxSpan(in: cues, startTime: \.startTime, endTime: \.endTime)
        #expect(maxSpan == 5)

        let atSix = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 6,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atSix.map(\.id) == [2])

        let atSeven = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 7,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atSeven.map(\.id) == [2, 3])

        let atFive = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 5,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atFive.map(\.id) == [1, 2])

        let before = SubtitleCuePolicy.activeCues(
            in: cues,
            at: -1,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(before.isEmpty)

        let empty = SubtitleCuePolicy.activeCues(
            in: [Cue](),
            at: 0,
            maxSpan: 0,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(empty.isEmpty)
    }

    @Test func activeCuesIncludeStartAndEndBoundaries() {
        let cues = [
            Cue(id: 1, startTime: 0, endTime: 5),
            Cue(id: 2, startTime: 5, endTime: 5),
            Cue(id: 3, startTime: 5, endTime: 9),
            Cue(id: 4, startTime: 10, endTime: 12)
        ]
        let maxSpan = SubtitleCuePolicy.maxSpan(in: cues, startTime: \.startTime, endTime: \.endTime)

        let atStart = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 0,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atStart.map(\.id) == [1])

        let atFive = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 5,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atFive.map(\.id) == [1, 2, 3])

        let atEnd = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 12,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(atEnd.map(\.id) == [4])

        let after = SubtitleCuePolicy.activeCues(
            in: cues,
            at: 13,
            maxSpan: maxSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        #expect(after.isEmpty)
    }
}
