//
//  IdentifiedItems.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI

extension IdentifiedArray where Element: Identifiable, ID == Element.ID {
    /// Keeps the first item when a response repeats an ID.
    init(deduplicating elements: some Sequence<Element>) {
        self.init(elements, uniquingIDsWith: { first, _ in first })
    }
}

extension IdentifiedArray where Element == BaseItemDto, ID == String? {
    /// Keeps items that can be opened by ID and drops repeated IDs.
    init(validItems elements: some Sequence<BaseItemDto>) {
        let valid = elements.filter { item in
            guard let id = item.id else { return false }
            return !id.isEmpty
        }
        self.init(valid, uniquingIDsWith: { first, _ in first })
    }

    mutating func append(validItems elements: some Sequence<BaseItemDto>) {
        for item in elements where item.id?.isEmpty == false {
            append(item)
        }
    }
}
