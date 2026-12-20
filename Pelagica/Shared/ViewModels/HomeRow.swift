//
//  HomeRow.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

struct HomeRow: Identifiable {
    let title: String
    let items: [BaseItemDto]
    let kind: HomeRowKind
    /// Set for library rows, so "See All" can load the full library.
    var libraryID: String?
    var collectionType: CollectionType?

    /// Stable across cache and network refreshes, so focus stays on the same row.
    var id: String {
        if let libraryID { return "library-\(libraryID)" }
        return "row-\(title)"
    }

    var isEmpty: Bool { items.isEmpty }
}
