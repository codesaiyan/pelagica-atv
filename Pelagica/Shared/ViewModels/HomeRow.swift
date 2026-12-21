//
//  HomeRow.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

nonisolated struct HomeRow: Identifiable {
    let title: String
    let items: [BaseItemDto]
    let kind: HomeRowKind
    /// Set for library rows, so "See All" can load the full library.
    let libraryID: String?
    let collectionType: CollectionType?

    init(
        title: String,
        items: [BaseItemDto],
        kind: HomeRowKind,
        libraryID: String? = nil,
        collectionType: CollectionType? = nil
    ) {
        self.title = title
        self.items = items
        self.kind = kind
        self.libraryID = libraryID
        self.collectionType = collectionType
    }

    /// Stable across cache and network refreshes, so focus stays on the same row.
    var id: String {
        if let libraryID { return "library-\(libraryID)" }
        return "row-\(title)"
    }

    var isEmpty: Bool { items.isEmpty }
}
