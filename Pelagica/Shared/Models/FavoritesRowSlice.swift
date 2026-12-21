//
//  FavoritesRowSlice.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Cuts a favorites row to its visible items and records whether another page exists.
nonisolated enum FavoritesRowSlice {
    struct Result {
        let items: [BaseItemDto]
        let hasMore: Bool
    }

    static func slice(_ items: [BaseItemDto], limit: Int) -> Result {
        guard limit > 0 else { return Result(items: [], hasMore: false) }
        return Result(
            items: Array(items.prefix(limit)),
            hasMore: items.count > limit
        )
    }
}
