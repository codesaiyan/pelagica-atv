//
//  LibraryType.swift
//  Pelagica
//

import JellyfinAPI

enum LibraryType: Hashable {
    case collection(CollectionType)
    case mixed

    static let supported: Set<LibraryType> = [
        .collection(.movies),
        .collection(.tvshows),
        .collection(.boxsets),
        .collection(.musicvideos),
        .collection(.playlists),
        .mixed,
    ]

    init?(view: BaseItemDto) {
        if let collectionType = view.collectionType {
            self = .collection(collectionType)
        } else if view.type == .collectionFolder {
            self = .mixed
        } else {
            return nil
        }
    }

    var isSupported: Bool { Self.supported.contains(self) }

    /// The item kinds a library's grid and "recently added" row list, nil when the library's direct children are shown as is.
    var itemTypes: [BaseItemKind]? {
        switch self {
        case .mixed: [.movie, .series, .video]
        case .collection(.movies): [.movie]
        case .collection(.tvshows): [.series]
        case .collection(.boxsets): [.boxSet]
        case .collection(.musicvideos): [.musicVideo]
        case .collection(.playlists): [.playlist]
        case .collection: nil
        }
    }

    /// Whether the watch filter applies, which only makes sense for movies and shows.
    var isFilterable: Bool {
        switch self {
        case .mixed, .collection(.movies), .collection(.tvshows): true
        case .collection: false
        }
    }

    var playsDirectly: Bool {
        if case .collection(let collectionType) = self { return collectionType.playsDirectly }
        return false
    }
}

extension BaseItemDto {
    var libraryType: LibraryType? { LibraryType(view: self) }

    var isSupportedLibrary: Bool { libraryType?.isSupported ?? false }
}
