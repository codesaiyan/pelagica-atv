//
//  MirrorView.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorView: Sendable, Hashable, Identifiable, Decodable, FetchableRecord {
    let id: String
    let name: String
    let collectionType: String?
    let itemType: String?
    let sortIndex: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case collectionType = "collection_type"
        case itemType = "item_type"
        case sortIndex = "sort_index"
    }

    var isSupportedLibrary: Bool {
        collectionType == CollectionType.movies.rawValue
            || collectionType == CollectionType.tvshows.rawValue
            || collectionType == CollectionType.boxsets.rawValue
    }

    var collection: CollectionType? {
        collectionType.flatMap(CollectionType.init(rawValue:))
    }

    /// The item type that sits directly under this view when browsing.
    var rootItemKind: BaseItemKind? {
        switch collection {
        case .movies: .movie
        case .tvshows: .series
        case .boxsets: .boxSet
        default: nil
        }
    }
}
