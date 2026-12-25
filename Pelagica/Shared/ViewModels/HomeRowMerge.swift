//
//  HomeRowMerge.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI

/// Replaces rows by stable row id while keeping row identity and order.
nonisolated enum HomeRowMerge {
    struct MergeResult {
        let rows: IdentifiedArrayOf<HomeRow>
        /// True when the row content stored in the shelf cache changed.
        let shelfChanged: Bool
    }

    static func merge(
        existing: IdentifiedArrayOf<HomeRow>,
        newRows: [HomeRow]
    ) -> IdentifiedArrayOf<HomeRow> {
        mergeResult(existing: existing, newRows: newRows).rows
    }

    static func mergeResult(
        existing: IdentifiedArrayOf<HomeRow>,
        newRows: [HomeRow]
    ) -> MergeResult {
        var rows = existing
        for newRow in newRows {
            rows.updateOrAppend(newRow)
        }
        let ids = Set(newRows.lazy.map(\.id))
        rows.removeAll { !ids.contains($0.id) }
        return MergeResult(rows: rows, shelfChanged: !hasSameShelfContent(rows, existing))
    }

    private static func hasSameShelfContent(
        _ lhs: IdentifiedArrayOf<HomeRow>,
        _ rhs: IdentifiedArrayOf<HomeRow>
    ) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (newRow, oldRow) in zip(lhs, rhs) where !sameShelfContent(newRow, oldRow) {
            return false
        }
        return true
    }

    private static func sameShelfContent(_ lhs: HomeRow, _ rhs: HomeRow) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.libraryID == rhs.libraryID
            && lhs.collectionType == rhs.collectionType
            && sameItems(lhs.items, rhs.items)
    }

    /// The shelf does not store media sources, and mirror rows carry extra metadata that the
    /// library rows do not request. Differences in those fields are not shelf changes.
    private static func sameItems(_ lhs: [BaseItemDto], _ rhs: [BaseItemDto]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (left, right) in zip(lhs, rhs) where normalized(left) != normalized(right) {
            return false
        }
        return true
    }

    private static func normalized(_ item: BaseItemDto) -> BaseItemDto {
        var item = item
        item.mediaSources = nil
        item.overview = nil
        item.originalTitle = nil
        item.parentID = nil
        item.sortName = nil
        item.dateCreated = nil
        item.people = nil
        return item
    }
}
