//
//  CachedHomeRow.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// One home row as it is kept on disk: only what the row needs to draw.
nonisolated struct CachedHomeRow: Codable {
    let index: Int
    let title: String
    let items: [BaseItemDto]
    let libraryID: String?
    let collectionType: CollectionType?
}
