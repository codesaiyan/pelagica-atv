//
//  CollectionSorting.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum CollectionSorting {
    static func sort(_ items: some Collection<BaseItemDto>, by option: CollectionSortOption) -> [BaseItemDto] {
        if option == .random {
            return items.shuffled()
        }

        let ascending = option != .premiereDateDesc
        return items.sorted { precedes($0, $1, ascending: ascending) }
    }

    /// Merges two lists already sorted with `sort(_:by:)`, keeping the first list ahead on ties.
    static func mergeSorted(
        _ first: [BaseItemDto],
        _ second: [BaseItemDto],
        by option: CollectionSortOption
    ) -> [BaseItemDto] {
        guard option != .random else { return sort(first + second, by: option) }
        let ascending = option != .premiereDateDesc
        var merged: [BaseItemDto] = []
        merged.reserveCapacity(first.count + second.count)
        var left = 0
        var right = 0
        while left < first.count, right < second.count {
            if precedes(second[right], first[left], ascending: ascending) {
                merged.append(second[right])
                right += 1
            } else {
                merged.append(first[left])
                left += 1
            }
        }
        if left < first.count { merged.append(contentsOf: first[left...]) }
        if right < second.count { merged.append(contentsOf: second[right...]) }
        return merged
    }

    private static func precedes(_ lhs: BaseItemDto, _ rhs: BaseItemDto, ascending: Bool) -> Bool {
        switch (releaseDate(for: lhs), releaseDate(for: rhs)) {
        case (nil, nil):
            return false
        case (nil, _):
            return false
        case (_, nil):
            return true
        case let (lhsDate?, rhsDate?):
            return ascending ? lhsDate < rhsDate : lhsDate > rhsDate
        }
    }

    private static func releaseDate(for item: BaseItemDto) -> Date? {
        if let date = item.premiereDate { return date }
        if let year = item.productionYear {
            return Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: 1, day: 1))
        }
        return nil
    }
}
