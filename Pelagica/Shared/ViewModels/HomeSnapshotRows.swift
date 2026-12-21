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
        sections: [HomeScreenSection]
    ) -> [Int: [HomeRow]] {
        sections.enumerated().reduce(into: [Int: [HomeRow]]()) { grouped, entry in
            let (index, section) = entry
            switch section {
            case .continueWatching:
                let row = HomeRow(
                    title: continueWatchingTitle(for: section),
                    items: snapshot.continueWatching,
                    kind: HomeModel.kind(for: section)
                        ?? .poster(detailText: HomeRowText.defaultDetailText)
                )
                grouped[index] = [row]
            case .libraryRows:
                grouped[index] = snapshot.libraryRows.map { row in
                    HomeRow(
                        title: row.view.name,
                        items: row.items,
                        kind: .poster(detailText: HomeRowText.defaultDetailText),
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
        sections: [HomeScreenSection]
    ) -> [Int: [HomeRow]] {
        cachedRows.reduce(into: [Int: [HomeRow]]()) { grouped, cached in
            guard cached.index < sections.count,
                  let kind = HomeModel.kind(for: sections[cached.index]) else { return }
            grouped[cached.index, default: []].append(HomeRow(
                title: cached.title,
                items: cached.items,
                kind: kind,
                libraryID: cached.libraryID,
                collectionType: cached.collectionType
            ))
        }
    }

    static func continueWatchingTitle(for section: HomeScreenSection) -> String {
        guard case .continueWatching(let config) = section else {
            return Strings.Home.continueWatching
        }
        return config.title.orDefault(Strings.Home.continueWatching)
    }
}
