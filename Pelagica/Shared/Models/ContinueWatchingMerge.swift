//
//  ContinueWatchingMerge.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum ContinueWatchingMerge {
    /// Keeps one card per movie or show. For a show, the highest season and episode wins,
    /// including a Next Up episode. Sorts the remaining cards by recency.
    static func merge(resume: [BaseItemDto], nextUp: [BaseItemDto], limit: Int) -> [BaseItemDto] {
        guard limit > 0, !resume.isEmpty || !nextUp.isEmpty else { return [] }
        var chosen: [String: Candidate] = [:]
        var order = 0
        for item in resume {
            consider(item, isResume: true, order: order, chosen: &chosen)
            order += 1
        }
        for item in nextUp {
            consider(item, isResume: false, order: order, chosen: &chosen)
            order += 1
        }
        let sorted = chosen.values.sorted { lhs, rhs in
            if lhs.recency != rhs.recency {
                return lhs.recency > rhs.recency
            }
            return lhs.order < rhs.order
        }
        return sorted.prefix(limit).map(\.item)
    }

    private struct Candidate {
        let key: String
        let item: BaseItemDto
        let isResume: Bool
        let order: Int
        let recency: Date
        let episode: EpisodePosition?
    }

    private struct EpisodePosition: Comparable {
        let season: Int
        let episode: Int

        static func < (lhs: EpisodePosition, rhs: EpisodePosition) -> Bool {
            lhs.season == rhs.season ? lhs.episode < rhs.episode : lhs.season < rhs.season
        }
    }

    private static func consider(
        _ item: BaseItemDto,
        isResume: Bool,
        order: Int,
        chosen: inout [String: Candidate]
    ) {
        guard let candidate = candidate(for: item, isResume: isResume, order: order) else { return }
        guard let existing = chosen[candidate.key] else {
            chosen[candidate.key] = candidate
            return
        }
        if isPreferred(candidate, over: existing) {
            chosen[candidate.key] = candidate
        }
    }

    private static func candidate(for item: BaseItemDto, isResume: Bool, order: Int) -> Candidate? {
        guard let key = groupKey(for: item) else { return nil }
        return Candidate(
            key: key,
            item: item,
            isResume: isResume,
            order: order,
            recency: recencyDate(for: item),
            episode: episodePosition(for: item)
        )
    }

    /// Higher season and episode first. Ties prefer Resume, then the newest watched date
    /// for Resume and the server order for Next Up.
    private static func isPreferred(_ candidate: Candidate, over existing: Candidate) -> Bool {
        switch (candidate.episode, existing.episode) {
        case let (new?, old?):
            if new != old { return new > old }
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        case (.none, .none):
            break
        }
        if candidate.isResume != existing.isResume {
            return candidate.isResume
        }
        if candidate.isResume && candidate.recency != existing.recency {
            return candidate.recency > existing.recency
        }
        return false
    }

    private static func episodePosition(for item: BaseItemDto) -> EpisodePosition? {
        guard let episode = item.indexNumber else { return nil }
        return EpisodePosition(season: item.parentIndexNumber ?? 0, episode: episode)
    }

    private static func groupKey(for item: BaseItemDto) -> String? {
        if let seriesID = item.seriesID, !seriesID.isEmpty {
            return "series:\(seriesID)"
        }
        guard let id = item.id, !id.isEmpty else { return nil }
        return "item:\(id)"
    }

    private static func recencyDate(for item: BaseItemDto) -> Date {
        item.userData?.lastPlayedDate ?? item.dateCreated ?? .distantPast
    }
}
