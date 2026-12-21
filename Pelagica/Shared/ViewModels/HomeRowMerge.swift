//
//  HomeRowMerge.swift
//  Pelagica
//

import IdentifiedCollections

/// Replaces rows by stable row id while keeping row identity and order.
nonisolated enum HomeRowMerge {
    static func merge(
        existing: IdentifiedArrayOf<HomeRow>,
        newRows: [HomeRow]
    ) -> IdentifiedArrayOf<HomeRow> {
        var rows = existing
        for newRow in newRows {
            rows.updateOrAppend(newRow)
        }
        let ids = Set(newRows.map(\.id))
        rows.removeAll { !ids.contains($0.id) }
        return rows
    }
}
