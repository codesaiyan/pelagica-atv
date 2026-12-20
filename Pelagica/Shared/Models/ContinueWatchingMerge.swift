//
//  ContinueWatchingMerge.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum ContinueWatchingMerge {
    /// Merges Resume before Next Up, keeps one card per movie or show, and sorts by recency.
    static func merge(resume: [BaseItemDto], nextUp: [BaseItemDto], limit: Int) -> [BaseItemDto] {
        guard limit > 0 else { return [] }
        var chosen: [String: BaseItemDto] = [:]
        var order: [String] = []
        for item in resume {
            guard let key = groupKey(for: item) else { continue }
            if let existing = chosen[key] {
                if recencyDate(for: item) > recencyDate(for: existing) {
                    chosen[key] = item
                }
            } else {
                chosen[key] = item
                order.append(key)
            }
        }
        for item in nextUp {
            guard let key = groupKey(for: item), chosen[key] == nil else { continue }
            chosen[key] = item
            order.append(key)
        }
        let sorted = order.compactMap { chosen[$0] }.sorted {
            recencyDate(for: $0) > recencyDate(for: $1)
        }
        return Array(sorted.prefix(limit))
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
