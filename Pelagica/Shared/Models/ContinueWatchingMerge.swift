//
//  ContinueWatchingMerge.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum ContinueWatchingMerge {
    /// Merges Resume before Next Up, keeps one card per movie or show, and sorts by recency.
    static func merge(resume: [BaseItemDto], nextUp: [BaseItemDto], limit: Int) -> [BaseItemDto] {
        guard limit > 0, !resume.isEmpty || !nextUp.isEmpty else { return [] }
        let resumeItems = resume.compactMap(keyedItem)
        let chosenResume = resumeItems.reduce(into: [String: BaseItemDto]()) { chosen, entry in
            guard let existing = chosen[entry.key] else {
                chosen[entry.key] = entry.item
                return
            }
            if recencyDate(for: entry.item) > recencyDate(for: existing) {
                chosen[entry.key] = entry.item
            }
        }
        let resumeOrder = orderedUniqueKeys(resumeItems.map(\.key))
        let nextItems = nextUp.compactMap(keyedItem).filter { chosenResume[$0.key] == nil }
        let chosenNext = firstItemByKey(nextItems)
        let nextOrder = orderedUniqueKeys(nextItems.map(\.key))
        let merged = resumeOrder.compactMap { chosenResume[$0] }
            + nextOrder.compactMap { chosenNext[$0] }
        let sorted = merged.sorted {
            recencyDate(for: $0) > recencyDate(for: $1)
        }
        return Array(sorted.prefix(limit))
    }

    private struct KeyedItem {
        let key: String
        let item: BaseItemDto
    }

    private static func keyedItem(_ item: BaseItemDto) -> KeyedItem? {
        guard let key = groupKey(for: item) else { return nil }
        return KeyedItem(key: key, item: item)
    }

    private static func firstItemByKey(_ entries: [KeyedItem]) -> [String: BaseItemDto] {
        entries.reduce(into: [String: BaseItemDto]()) { chosen, entry in
            if chosen[entry.key] == nil {
                chosen[entry.key] = entry.item
            }
        }
    }

    private static func orderedUniqueKeys(_ keys: [String]) -> [String] {
        keys.reduce(into: (seen: Set<String>(), order: [String]())) { result, key in
            if result.seen.insert(key).inserted {
                result.order.append(key)
            }
        }.order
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
