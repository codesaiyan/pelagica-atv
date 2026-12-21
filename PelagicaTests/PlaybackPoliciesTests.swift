import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct PlaybackProgressPolicyTests {
    @Test func reportDueUsesFirstAndIntervalThresholds() {
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 1.9, lastReported: 0))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 2, lastReported: 0))
        #expect(!PlaybackProgressPolicy.isReportDue(currentSeconds: 11.9, lastReported: 2))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 12, lastReported: 2))
        #expect(PlaybackProgressPolicy.isReportDue(currentSeconds: 30, lastReported: 20))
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
    }

    private struct Cue {
        let id: Int
        let startTime: TimeInterval
        let endTime: TimeInterval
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
}
