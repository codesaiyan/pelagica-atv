import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Home row text")
struct HomeRowTextTests {
    private let fixedLocale = Locale(identifier: "en_US_POSIX")

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private var utcTimeStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .omitted,
            time: .shortened,
            locale: fixedLocale,
            calendar: utcCalendar,
            timeZone: utcCalendar.timeZone
        )
    }

    @Test func defaultDetailTextUsesPremiereYear() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = Date(timeIntervalSince1970: 1_577_836_800)
        #expect(HomeRowText.defaultDetailText(item, calendar: utcCalendar) == "2020")
        #expect(
            HomeRowText.defaultDetailText(
                BaseItemDto(id: "empty", type: .movie),
                calendar: utcCalendar
            ) == ""
        )
        let detailText = HomeRowText.defaultDetailText(calendar: utcCalendar)
        #expect(detailText(item) == "2020")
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

        #expect(HomeRowText.detailLineText(
            for: item, lines: nil, now: now, calendar: utcCalendar, locale: fixedLocale
        ) == "12m left")
        #expect(HomeRowText.detailLineText(
            for: item, lines: [], now: now, calendar: utcCalendar, locale: fixedLocale
        ) == "12m left")
        #expect(
            HomeRowText.detailLineText(
                for: item,
                lines: [.progressPercentage, .episodeInfo, .parentTitle],
                now: now,
                calendar: utcCalendar,
                locale: fixedLocale
            ) == "33% watched • S2:E4 • Series"
        )
    }

    @Test func endsAtUsesThePassedDate() {
        var item = BaseItemDto(type: .movie)
        item.runTimeTicks = 36_000_000_000
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expected = Strings.Common.endsAt(
            now.addingTimeInterval(3600).formatted(utcTimeStyle)
        )
        #expect(HomeRowText.detailLineText(
            for: item, lines: [.endsAt], now: now, calendar: utcCalendar, locale: fixedLocale
        ) == expected)
    }

    @Test func titleLineHandlesMissingNamesAndEpisodeFields() {
        let empty = BaseItemDto(id: "empty", type: .movie)
        #expect(HomeRowText.titleLineText(for: empty, titleLine: .itemTitle) == Strings.Common.noTitle)
        #expect(HomeRowText.titleLineText(for: empty, titleLine: .parentTitle) == Strings.Common.noTitle)
        #expect(HomeRowText.titleLineText(for: empty, titleLine: .itemTitleWithEpisodeInfo) == Strings.Common.noTitle)

        let named = BaseItemDto(id: "episode", name: "Episode", type: .episode)
        #expect(HomeRowText.titleLineText(for: named, titleLine: .parentTitle) == "Episode")
        #expect(HomeRowText.titleLineText(for: named, titleLine: .itemTitleWithEpisodeInfo) == "Episode")

        let numbered = BaseItemDto(
            id: "episode",
            indexNumber: 2,
            parentIndexNumber: 1,
            seriesID: "series",
            type: .episode
        )
        #expect(
            HomeRowText.titleLineText(for: numbered, titleLine: .itemTitleWithEpisodeInfo)
                == "S1:E2 - \(Strings.Common.noTitle)"
        )
    }

    @Test func detailLinesSkipMissingFieldsAndKeepOrder() {
        let empty = BaseItemDto(id: "movie", type: .movie)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(HomeRowText.detailLineText(
            for: empty, lines: nil, now: now, calendar: utcCalendar, locale: fixedLocale
        ) == "")
        #expect(HomeRowText.detailLineText(
            for: empty,
            lines: [.progressPercentage, .timeRemaining, .endsAt, .episodeInfo, .parentTitle],
            now: now,
            calendar: utcCalendar,
            locale: fixedLocale
        ) == "")
        #expect(HomeRowText.detailLineText(
            for: empty, lines: [.none], now: now, calendar: utcCalendar, locale: fixedLocale
        ) == "")

        var item = BaseItemDto(
            id: "episode",
            indexNumber: 4,
            parentIndexNumber: 2,
            type: .episode,
            userData: UserItemDataDto(key: "episode", playbackPositionTicks: 3_600_000_000)
        )
        item.runTimeTicks = 10_800_000_000
        #expect(
            HomeRowText.detailLineText(
                for: item,
                lines: [.parentTitle, .episodeInfo, .none],
                now: now,
                calendar: utcCalendar,
                locale: fixedLocale
            ) == "S2:E4"
        )
        #expect(HomeRowText.detailLineText(
            for: item,
            lines: [.progressPercentage],
            now: now,
            calendar: utcCalendar,
            locale: fixedLocale
        ) == "33% watched")
    }

    @Test func remainingTimeClampsWatchedOverRuntimeToZero() {
        var item = BaseItemDto(
            id: "movie",
            type: .movie,
            userData: UserItemDataDto(key: "movie", playbackPositionTicks: 7_200_000_000)
        )
        item.runTimeTicks = 3_600_000_000
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(HomeRowText.detailLineText(
            for: item, lines: [.timeRemaining], now: now, calendar: utcCalendar, locale: fixedLocale
        ) == "0m left")
        let expectedEnd = Strings.Common.endsAt(now.formatted(utcTimeStyle))
        #expect(HomeRowText.detailLineText(
            for: item, lines: [.endsAt], now: now, calendar: utcCalendar, locale: fixedLocale
        ) == expectedEnd)
    }

    @Test func readableTimeFormatsHoursAndMinutes() {
        #expect(HomeRowText.readableTime(ticks: 0) == "0m")
        #expect(HomeRowText.readableTime(ticks: 36_000_000_000) == "1h")
        #expect(HomeRowText.readableTime(ticks: 73_800_000_000) == "2h 3m")
    }
}
