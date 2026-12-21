//
//  DetailBadges.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum DetailBadges {
    static let defaultBadges: [DetailBadge] = [.releaseYear, .communityRating, .episodeNumber]

    static func value(
        for item: BaseItemDto,
        type: DetailBadge,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> DetailBadgeValue? {
        switch type {
        case .releaseYear, .releaseYearAndMonth, .releaseDate:
            return releaseDateValue(for: item, type: type, calendar: calendar, locale: locale)
        case .communityRating, .criticsRating:
            return ratingValue(for: item, type: type)
        case .playDuration, .playEnd, .duration:
            return durationValue(for: item, type: type, now: now, calendar: calendar, locale: locale)
        case .seasonCount, .episodeCount:
            return countValue(for: item, type: type)
        case .ageRating:
            return ageRatingValue(for: item)
        case .episodeNumber:
            return episodeNumberValue(for: item)
        case .videoQuality:
            return videoQualityValue(for: item)
        }
    }

    private static func releaseDateValue(
        for item: BaseItemDto,
        type: DetailBadge,
        calendar: Calendar,
        locale: Locale
    ) -> DetailBadgeValue? {
        guard let date = item.premiereDate else { return nil }
        let style = Date.FormatStyle(
            date: .omitted,
            time: .omitted,
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone
        )
        switch type {
        case .releaseYear:
            return DetailBadgeValue(text: String(calendar.component(.year, from: date)))
        case .releaseYearAndMonth:
            return DetailBadgeValue(text: date.formatted(style.month(.wide).year()))
        case .releaseDate:
            return DetailBadgeValue(text: date.formatted(style.month(.wide).day().year()))
        default:
            return nil
        }
    }

    private static func ratingValue(for item: BaseItemDto, type: DetailBadge) -> DetailBadgeValue? {
        switch type {
        case .communityRating:
            guard let rating = item.communityRating else { return nil }
            return DetailBadgeValue(text: rating.formatted(.number.precision(.fractionLength(1))), icon: .star)
        case .criticsRating:
            guard let rating = item.criticRating else { return nil }
            return DetailBadgeValue(text: "\(Int(rating.rounded()))%", icon: .award)
        default:
            return nil
        }
    }

    private static func durationValue(
        for item: BaseItemDto,
        type: DetailBadge,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> DetailBadgeValue? {
        guard let ticks = item.runTimeTicks else { return nil }
        switch type {
        case .playDuration, .duration:
            return DetailBadgeValue(text: readableTime(ticks: ticks))
        case .playEnd:
            let endsAt = now.addingTimeInterval(Double(ticks) / 10_000_000)
            let style = Date.FormatStyle(
                date: .omitted,
                time: .shortened,
                locale: locale,
                calendar: calendar,
                timeZone: calendar.timeZone
            )
            return DetailBadgeValue(text: Strings.Common.endsAt(endsAt.formatted(style)))
        default:
            return nil
        }
    }

    private static func countValue(for item: BaseItemDto, type: DetailBadge) -> DetailBadgeValue? {
        switch type {
        case .seasonCount:
            guard let count = item.childCount else { return nil }
            return DetailBadgeValue(text: Strings.Common.seasonCount(count))
        case .episodeCount:
            guard let count = item.recursiveItemCount else { return nil }
            return DetailBadgeValue(text: Strings.Common.episodeCount(count))
        default:
            return nil
        }
    }

    private static func ageRatingValue(for item: BaseItemDto) -> DetailBadgeValue? {
        guard let rating = item.officialRating else { return nil }
        return DetailBadgeValue(text: rating)
    }

    private static func episodeNumberValue(for item: BaseItemDto) -> DetailBadgeValue? {
        guard let season = item.parentIndexNumber, let episode = item.indexNumber else { return nil }
        return DetailBadgeValue(text: Strings.Item.seasonEpisode(season, episode))
    }

    private static func videoQualityValue(for item: BaseItemDto) -> DetailBadgeValue? {
        guard let streams = item.mediaStreams else { return nil }
        return DetailBadgeValue(text: videoQualityLabel(streams: streams))
    }

    private static func readableTime(ticks: Int) -> String {
        let totalMinutes = ticks / 10_000_000 / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    private static func videoQualityLabel(streams: [MediaStream]) -> String {
        let videoStream = streams
            .filter { $0.type == .video }
            .max { ($0.height ?? 0) < ($1.height ?? 0) }
        guard let height = videoStream?.height, height > 0 else { return Strings.Player.unknown }

        switch height {
        case 2160...: return "4K"
        case 1440..<2160: return "2K"
        case 1080..<1440: return "Full HD"
        case 720..<1080: return "HD"
        case 480..<720: return "SD"
        default: return "Potato Quality"
        }
    }
}
