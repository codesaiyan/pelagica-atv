//
//  ItemDetailMedia.swift
//  Pelagica
//
//  Jellyfin item facts, labels, versions, tracks and artwork needed by the
//  tvOS detail page.
//

import Foundation
import Get
import JellyfinAPI

// MARK: - Facts

struct DetailMediaFacts: Equatable {
    var tokens: [String]
    var contentRating: String?

    var isEmpty: Bool {
        tokens.isEmpty && contentRating == nil
    }
}

enum DetailFactsFormatter {
    static func facts(for item: BaseItemDto) -> DetailMediaFacts {
        var tokens: [String] = []

        if item.type == .episode, let episodeLabel = item.detailEpisodeLabel {
            tokens.append(episodeLabel)
        }
        if let year = item.productionYear {
            tokens.append(String(year))
        }
        if item.type == .movie || item.type == .episode || item.detailIsClip,
           let duration = item.detailRunTimeSeconds, duration >= 60 {
            tokens.append(duration.detailDurationText)
        }
        tokens += (item.genres ?? []).prefix(2)

        let rating = item.officialRating?.trimmingCharacters(in: .whitespacesAndNewlines)
        return DetailMediaFacts(
            tokens: tokens,
            contentRating: rating?.isEmpty == false ? rating : nil
        )
    }
}

extension TimeInterval {
    /// "2h 3m" or "45m".
    var detailDurationText: String {
        let minutes = Int(self / 60)
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        if hours > 0 {
            return "\(hours)h \(remainingMinutes)m"
        }
        return "\(remainingMinutes)m"
    }
}

enum RemainingTimeFormatter {
    /// "23 min" without the label.
    static func shortText(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        guard let duration, let viewOffset, viewOffset > 0, duration > viewOffset else { return nil }
        let minutes = max(1, Int(((duration - viewOffset) / 60).rounded()))
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "23 min left".
    static func text(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        shortText(duration: duration, viewOffset: viewOffset).map { "\($0) left" }
    }
}

extension BaseItemDto {
    var detailPrimaryLabel: String {
        if let seriesName, !seriesName.isEmpty {
            return seriesName
        }
        if let seasonName, !seasonName.isEmpty {
            return seasonName
        }
        return name ?? DetailStrings.noTitle
    }

    /// Series and episodes show the episode or season name under the series title.
    var detailSecondaryLabel: String? {
        switch type {
        case .season, .episode:
            return name
        default:
            return nil
        }
    }

    var detailEpisodeLabel: String? {
        guard type == .episode, let parent = parentIndexNumber, let index = indexNumber else { return nil }
        return DetailStrings.seasonEpisode(parent, index)
    }

    var detailRunTimeSeconds: TimeInterval? {
        runTimeTicks.map { Double($0) / 10_000_000 }
    }

    var detailDurationText: String? {
        detailRunTimeSeconds.map { $0.detailDurationText }
    }

    var detailIsPlayed: Bool {
        userData?.isPlayed ?? false
    }

    var detailPlaybackPositionTicks: Int {
        userData?.playbackPositionTicks ?? 0
    }

    var detailHasProgress: Bool {
        detailPlaybackPositionTicks > 0 && !detailIsPlayed
    }

    var detailProgress: Double? {
        guard !detailIsPlayed,
              detailPlaybackPositionTicks > 0,
              let runtime = runTimeTicks, runtime > 0 else { return nil }
        return min(1, max(0, Double(detailPlaybackPositionTicks) / Double(runtime)))
    }

    var detailShortRemainingTimeText: String? {
        RemainingTimeFormatter.shortText(
            duration: detailRunTimeSeconds,
            viewOffset: detailPlaybackPositionTicks > 0
                ? Double(detailPlaybackPositionTicks) / 10_000_000
                : nil
        )
    }

    var detailRemainingTimeText: String? {
        RemainingTimeFormatter.text(
            duration: detailRunTimeSeconds,
            viewOffset: detailPlaybackPositionTicks > 0
                ? Double(detailPlaybackPositionTicks) / 10_000_000
                : nil
        )
    }

    var detailSeasonProgress: EpisodeProgress? {
        guard type == .season else { return nil }
        if let childCount, childCount > 0, let unplayed = userData?.unplayedItemCount {
            return EpisodeProgress(watched: max(0, childCount - unplayed), total: childCount)
        }
        return nil
    }

    var detailStartedSeasonProgress: EpisodeProgress? {
        guard let progress = detailSeasonProgress, progress.watched > 0 else { return nil }
        return progress
    }

    /// Hero secondary title for card menus and episode rows.
    var detailEpisodeEyebrow: String {
        let number = indexNumber.map(DetailStrings.episodeNumber) ?? DetailStrings.episode
        guard let runtime = detailDurationText, !runtime.isEmpty else { return number }
        return "\(number) · \(runtime)"
    }

    var detailImageTag: String? {
        imageTags?["Primary"]
    }

    var detailBackdropTag: String? {
        backdropImageTags?.first
    }

    var detailCanFavorite: Bool {
        [.movie, .series, .season, .episode].contains(type)
    }

    /// Jellyfin files extras as `Video` or `Trailer`; both act as clips here.
    var detailIsClip: Bool {
        guard let raw = type?.rawValue.lowercased() else { return false }
        return raw == "video" || raw == "trailer"
    }
}
