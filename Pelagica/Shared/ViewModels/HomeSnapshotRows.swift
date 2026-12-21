//
//  HomeSnapshotRows.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure mapping from cached or mirror data into Home rows by section index.
nonisolated enum HomeSnapshotRows {
    static func snapshot(
        _ snapshot: MirrorHomeSnapshot,
        sections: [HomeScreenSection],
        calendar: Calendar
    ) -> [Int: [HomeRow]] {
        let detailText = HomeRowText.defaultDetailText(calendar: calendar)
        return sections.enumerated().reduce(into: [Int: [HomeRow]]()) { grouped, entry in
            let (index, section) = entry
            switch section {
            case .continueWatching:
                let row = HomeRow(
                    title: HomeSectionPolicy.continueWatchingTitle(for: section),
                    items: snapshot.continueWatching,
                    kind: HomeSectionPolicy.rowKind(for: section, calendar: calendar)
                        ?? .poster(detailText: detailText)
                )
                grouped[index] = [row]
            case .libraryRows:
                grouped[index] = snapshot.libraryRows.map { row in
                    HomeRow(
                        title: row.view.name,
                        items: row.items,
                        kind: .poster(detailText: detailText),
                        libraryID: row.view.id,
                        collectionType: row.view.collection
                    )
                }
            case .mediaBar:
                break
            }
        }
    }

    static func cached(
        _ cachedRows: [CachedHomeRow],
        sections: [HomeScreenSection],
        calendar: Calendar
    ) -> [Int: [HomeRow]] {
        cachedRows.reduce(into: [Int: [HomeRow]]()) { grouped, cached in
            guard cached.index >= 0, cached.index < sections.count,
                  let kind = HomeSectionPolicy.rowKind(
                      for: sections[cached.index],
                      calendar: calendar
                  ) else { return }
            grouped[cached.index, default: []].append(HomeRow(
                title: cached.title,
                items: cached.items,
                kind: kind,
                libraryID: cached.libraryID,
                collectionType: cached.collectionType
            ))
        }
    }
}
