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
    /// Stable across cache and network refreshes, so focus stays on the same row.
    let id: String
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
        self.id = libraryID.map { "library-\($0)" } ?? "row-\(title)"
        self.title = title
        self.items = items
        self.kind = kind
        self.libraryID = libraryID
        self.collectionType = collectionType
    }

    var isEmpty: Bool { items.isEmpty }
}
