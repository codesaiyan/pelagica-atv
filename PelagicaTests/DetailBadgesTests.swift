import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Detail badges")
struct DetailBadgesTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    @Test func releaseYearUsesThePassedCalendar() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = Date(timeIntervalSince1970: 1_577_836_800)
        #expect(
            DetailBadges.value(for: item, type: .releaseYear, calendar: utcCalendar)?.text == "2020"
        )
    }

    @Test func durationAndPlayEndFormatFromTicks() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.runTimeTicks = 73_800_000_000
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(DetailBadges.value(for: item, type: .duration, now: now)?.text == "2h 3m")
        let expectedEnd = Strings.Common.endsAt(
            now.addingTimeInterval(7380).formatted(date: .omitted, time: .shortened)
        )
        #expect(DetailBadges.value(for: item, type: .playEnd, now: now)?.text == expectedEnd)
    }

    @Test func missingFieldsReturnNoBadge() {
        let item = BaseItemDto(id: "movie", type: .movie)
        #expect(DetailBadges.value(for: item, type: .releaseYear) == nil)
        #expect(DetailBadges.value(for: item, type: .communityRating) == nil)
        #expect(DetailBadges.value(for: item, type: .seasonCount) == nil)
        #expect(DetailBadges.value(for: item, type: .videoQuality) == nil)
    }

    @Test func countsAndEpisodeNumberUseExistingLabels() {
        var series = BaseItemDto(id: "series", type: .series)
        series.childCount = 3
        series.recursiveItemCount = 12
        #expect(DetailBadges.value(for: series, type: .seasonCount)?.text == Strings.Common.seasonCount(3))
        #expect(DetailBadges.value(for: series, type: .episodeCount)?.text == Strings.Common.episodeCount(12))

        let episode = BaseItemDto(id: "episode", indexNumber: 4, parentIndexNumber: 2, type: .episode)
        #expect(DetailBadges.value(for: episode, type: .episodeNumber)?.text == Strings.Item.seasonEpisode(2, 4))
    }
}
