//
//  HomeRowText.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure text formatting for home row cards and Continue Watching labels.
nonisolated enum HomeRowText {
    static func defaultDetailText(_ item: BaseItemDto, calendar: Calendar) -> String {
        item.premiereDate.map { String(calendar.component(.year, from: $0)) } ?? ""
    }

    static func defaultDetailText(calendar: Calendar) -> @Sendable (BaseItemDto) -> String {
        { item in defaultDetailText(item, calendar: calendar) }
    }

    static func titleLineText(for item: BaseItemDto, titleLine: ContinueWatchingTitleLine?) -> String {
        let fallbackName = item.name ?? item.seriesName ?? Strings.Common.noTitle
        switch titleLine ?? .itemTitleWithEpisodeInfo {
        case .itemTitle:
            return item.name ?? Strings.Common.noTitle
        case .parentTitle:
            return item.seriesName ?? item.name ?? Strings.Common.noTitle
        case .itemTitleWithEpisodeInfo:
            if item.seriesID != nil, let season = item.parentIndexNumber, let episode = item.indexNumber {
                return "S\(season):E\(episode) - \(fallbackName)"
            }
            return fallbackName
        }
    }

    static func detailLineText(
        for item: BaseItemDto,
        lines: [ContinueWatchingDetailLine]?,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> String {
        let resolvedLines = lines.flatMap { $0.isEmpty ? nil : $0 } ?? [.timeRemaining]
        let parts: [String] = resolvedLines.compactMap { line -> String? in
            switch line {
            case .progressPercentage:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                return Strings.Home.progressWatched(Int(Double(watched) / Double(runtime) * 100))
            case .timeRemaining:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                return Strings.Home.timeRemaining(readableTime(ticks: max(runtime - watched, 0)))
            case .endsAt:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                let remainingSeconds = Double(max(runtime - watched, 0)) / 10_000_000
                let endsAt = now.addingTimeInterval(remainingSeconds)
                let style = Date.FormatStyle(
                    date: .omitted,
                    time: .shortened,
                    locale: locale,
                    calendar: calendar,
                    timeZone: calendar.timeZone
                )
                return Strings.Common.endsAt(endsAt.formatted(style))
            case .episodeInfo:
                guard let season = item.parentIndexNumber, let episode = item.indexNumber else { return nil }
                return "S\(season):E\(episode)"
            case .parentTitle:
                return item.seriesName
            case .none:
                return nil
            }
        }
        return parts.joined(separator: " • ")
    }

    static func readableTime(ticks: Int) -> String {
        let totalMinutes = ticks / 10_000_000 / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
