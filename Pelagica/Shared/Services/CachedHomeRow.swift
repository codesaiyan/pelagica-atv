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

nonisolated extension BaseItemDto {
    /// Copy for mirror blobs and disk caches that do not need stream details.
    func withoutMediaSources() -> BaseItemDto {
        var copy = self
        copy.mediaSources = nil
        return copy
    }
}
