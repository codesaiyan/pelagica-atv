import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Detail badges")
struct DetailBadgesTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
    private let fixedLocale = Locale(identifier: "en_US_POSIX")

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private var utcDateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .omitted,
            time: .omitted,
            locale: fixedLocale,
            calendar: utcCalendar,
            timeZone: utcCalendar.timeZone
        )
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

    private func badge(
        for item: BaseItemDto,
        type: DetailBadge,
        now: Date? = nil,
        calendar: Calendar? = nil,
        locale: Locale? = nil
    ) -> DetailBadgeValue? {
        DetailBadges.value(
            for: item,
            type: type,
            now: now ?? fixedNow,
            calendar: calendar ?? utcCalendar,
            locale: locale ?? fixedLocale
        )
    }

    @Test func releaseYearUsesThePassedCalendar() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = Date(timeIntervalSince1970: 1_577_836_800)
        #expect(badge(for: item, type: .releaseYear)?.text == "2020")
    }

    @Test func releaseYearUsesPassedCalendarTimezone() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = Date(timeIntervalSince1970: 1_609_444_800)
        var plus14 = Calendar(identifier: .gregorian)
        plus14.timeZone = TimeZone(secondsFromGMT: 14 * 3600) ?? .current
        #expect(badge(for: item, type: .releaseYear)?.text == "2020")
        #expect(badge(for: item, type: .releaseYear, calendar: plus14)?.text == "2021")
    }

    @Test func releaseDateBadgesUseItemDate() {
        let date = utcCalendar.date(from: DateComponents(year: 2020, month: 6, day: 15, hour: 12))
            ?? .distantPast
        var item = BaseItemDto(id: "movie", type: .movie)
        item.premiereDate = date
        #expect(
            badge(for: item, type: .releaseYearAndMonth)?.text
                == date.formatted(utcDateStyle.month(.wide).year())
        )
        #expect(
            badge(for: item, type: .releaseDate)?.text
                == date.formatted(utcDateStyle.month(.wide).day().year())
        )
    }

    @Test func durationBadgesFormatFromTicks() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.runTimeTicks = 73_800_000_000
        #expect(badge(for: item, type: .duration)?.text == "2h 3m")
        #expect(badge(for: item, type: .playDuration)?.text == "2h 3m")

        item.runTimeTicks = 0
        #expect(badge(for: item, type: .duration)?.text == "0m")
        item.runTimeTicks = 590_000_000
        #expect(badge(for: item, type: .duration)?.text == "0m")
        item.runTimeTicks = 36_000_000_000
        #expect(badge(for: item, type: .duration)?.text == "1h")
    }

    @Test func playEndUsesPassedNowAndHandlesMissingRuntime() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.runTimeTicks = 73_800_000_000
        let expected = Strings.Common.endsAt(
            fixedNow.addingTimeInterval(7380).formatted(utcTimeStyle)
        )
        #expect(badge(for: item, type: .playEnd, now: fixedNow)?.text == expected)

        item.runTimeTicks = nil
        #expect(badge(for: item, type: .playEnd, now: fixedNow) == nil)

        item.runTimeTicks = 0
        let expectedNow = Strings.Common.endsAt(fixedNow.formatted(utcTimeStyle))
        #expect(badge(for: item, type: .playEnd, now: fixedNow)?.text == expectedNow)
    }

    @Test func missingFieldsReturnNoBadgeForEveryType() {
        let item = BaseItemDto(id: "movie", type: .movie)
        let types: [DetailBadge] = [
            .releaseYear, .releaseYearAndMonth, .releaseDate,
            .communityRating, .criticsRating,
            .playDuration, .playEnd, .seasonCount, .episodeCount,
            .ageRating, .episodeNumber, .duration, .videoQuality
        ]
        for type in types {
            #expect(badge(for: item, type: type) == nil)
        }
    }

    @Test func ratingsUseExpectedIconsAndRounding() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.communityRating = 8.45
        let community = badge(for: item, type: .communityRating)
        #expect(community?.text == 8.45.formatted(.number.precision(.fractionLength(1))))
        #expect(community?.icon == .star)

        item.criticRating = 84.6
        let critics = badge(for: item, type: .criticsRating)
        #expect(critics?.text == "85%")
        #expect(critics?.icon == .award)

        item.criticRating = 0
        #expect(badge(for: item, type: .criticsRating)?.text == "0%")
    }

    @Test func countsAndEpisodeNumberUseExistingLabels() {
        var series = BaseItemDto(id: "series", type: .series)
        series.childCount = 3
        series.recursiveItemCount = 12
        #expect(badge(for: series, type: .seasonCount)?.text == Strings.Common.seasonCount(3))
        #expect(badge(for: series, type: .episodeCount)?.text == Strings.Common.episodeCount(12))

        series.childCount = 1
        series.recursiveItemCount = 1
        #expect(badge(for: series, type: .seasonCount)?.text == Strings.Common.seasonCount(1))
        #expect(badge(for: series, type: .episodeCount)?.text == Strings.Common.episodeCount(1))

        let episode = BaseItemDto(id: "episode", indexNumber: 4, parentIndexNumber: 2, type: .episode)
        #expect(badge(for: episode, type: .episodeNumber)?.text == Strings.Item.seasonEpisode(2, 4))
        #expect(badge(for: BaseItemDto(indexNumber: 4, type: .episode), type: .episodeNumber) == nil)
        #expect(badge(for: BaseItemDto(parentIndexNumber: 2, type: .episode), type: .episodeNumber) == nil)
    }

    @Test func ageRatingUsesOfficialRatingString() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.officialRating = "PG-13"
        let value = badge(for: item, type: .ageRating)
        #expect(value?.text == "PG-13")
        #expect(value?.icon == nil)
    }

    @Test func videoQualityUsesHighestVideoStream() {
        var item = BaseItemDto(id: "movie", type: .movie)
        item.mediaStreams = []
        #expect(badge(for: item, type: .videoQuality)?.text == Strings.Player.unknown)

        var standard = MediaStream(index: 1, type: .video)
        standard.height = 480
        var full = MediaStream(index: 2, type: .video)
        full.height = 1080
        var audio = MediaStream(index: 3, type: .audio)
        audio.height = 4320
        item.mediaStreams = [standard, full, audio]
        #expect(badge(for: item, type: .videoQuality)?.text == "Full HD")
    }

    @Test func videoQualityThresholds() {
        #expect(quality(for: 2160) == "4K")
        #expect(quality(for: 4320) == "4K")
        #expect(quality(for: 1440) == "2K")
        #expect(quality(for: 1439) == "Full HD")
        #expect(quality(for: 1080) == "Full HD")
        #expect(quality(for: 720) == "HD")
        #expect(quality(for: 480) == "SD")
        #expect(quality(for: 479) == "Potato Quality")
        #expect(quality(for: 0) == Strings.Player.unknown)
        #expect(quality(for: nil) == Strings.Player.unknown)
    }

    @Test func defaultBadgesKeepOrder() {
        #expect(DetailBadges.defaultBadges == [.releaseYear, .communityRating, .episodeNumber])
    }

    private func quality(for height: Int?) -> String? {
        var stream = MediaStream(index: 1, type: .video)
        stream.height = height
        var item = BaseItemDto(id: "movie", type: .movie)
        item.mediaStreams = [stream]
        return badge(for: item, type: .videoQuality)?.text
    }
}
