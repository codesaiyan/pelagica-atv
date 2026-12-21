import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Home row text")
struct HomeRowTextTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    @Test func defaultDetailTextUsesPremiereYear() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = Date(timeIntervalSince1970: 1_577_836_800)
        #expect(HomeRowText.defaultDetailText(item, calendar: utcCalendar) == "2020")
        #expect(HomeRowText.defaultDetailText(BaseItemDto(id: "empty", type: .movie), calendar: utcCalendar) == "")
    }

    @Test func titleLineStylesMatchTheirSetting() {
        let episode = BaseItemDto(
            id: "episode",
            indexNumber: 2,
            name: "Episode Name",
            parentIndexNumber: 1,
            seriesID: "series",
            seriesName: "Series Name",
            type: .episode
        )
        #expect(HomeRowText.titleLineText(for: episode, titleLine: .itemTitle) == "Episode Name")
        #expect(HomeRowText.titleLineText(for: episode, titleLine: .parentTitle) == "Series Name")
        #expect(HomeRowText.titleLineText(for: episode, titleLine: .itemTitleWithEpisodeInfo) == "S1:E2 - Episode Name")
        #expect(HomeRowText.titleLineText(for: episode, titleLine: nil) == "S1:E2 - Episode Name")
    }

    @Test func detailLinesJoinPartsAndDefaultToTimeRemaining() {
        var item = BaseItemDto(
            id: "episode",
            indexNumber: 4,
            parentIndexNumber: 2,
            seriesName: "Series",
            type: .episode,
            userData: UserItemDataDto(key: "episode", playbackPositionTicks: 3_600_000_000)
        )
        item.runTimeTicks = 10_800_000_000
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(HomeRowText.detailLineText(for: item, lines: nil, now: now) == "12m left")
        #expect(HomeRowText.detailLineText(for: item, lines: [], now: now) == "12m left")
        #expect(
            HomeRowText.detailLineText(
                for: item,
                lines: [.progressPercentage, .episodeInfo, .parentTitle],
                now: now
            ) == "33% watched • S2:E4 • Series"
        )
    }

    @Test func endsAtUsesThePassedDate() {
        var item = BaseItemDto(type: .movie)
        item.runTimeTicks = 36_000_000_000
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expected = Strings.Common.endsAt(
            now.addingTimeInterval(3600).formatted(date: .omitted, time: .shortened)
        )
        #expect(HomeRowText.detailLineText(for: item, lines: [.endsAt], now: now) == expected)
    }

    @Test func readableTimeFormatsHoursAndMinutes() {
        #expect(HomeRowText.readableTime(ticks: 0) == "0m")
        #expect(HomeRowText.readableTime(ticks: 36_000_000_000) == "1h")
        #expect(HomeRowText.readableTime(ticks: 73_800_000_000) == "2h 3m")
    }
}
