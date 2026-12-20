//
//  MirrorModels.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

/// JSON used for the DTO blob. Dates use the same ISO 8601 rules as JellyfinAPI,
/// so an encode/decode round trip keeps the model unchanged.
nonisolated enum MirrorJSON {
    private static let utc = TimeZone(secondsFromGMT: 0) ?? .gmt
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: utc)
    private static let wholeSeconds = Date.ISO8601FormatStyle(timeZone: utc)
    private static let decodingStyles = [
        fractional,
        wholeSeconds,
        fractional.year().month().day().time(includingFractionalSeconds: true),
        wholeSeconds.year().month().day().time(includingFractionalSeconds: false)
    ]

    static func encode(_ item: BaseItemDto) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let milliseconds = (date.timeIntervalSince1970 * 1000 + 0.5).rounded(.down)
            let reference = milliseconds - Date.timeIntervalBetween1970AndReferenceDate * 1000
            let representable = Date(timeIntervalSinceReferenceDate: (reference / 1000).nextUp)
            var container = encoder.singleValueContainer()
            try container.encode(fractional.format(representable))
        }
        return try encoder.encode(item)
    }

    static func decode(_ data: Data) throws -> BaseItemDto {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            let suffix = string.suffix(3)
            let normalized = suffix.first == "+" || suffix.first == "-" ? string + ":00" : string
            for style in decodingStyles {
                if let match = normalized.wholeMatch(of: style) {
                    return match.output
                }
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid Jellyfin date: \(string)")
        }
        return try decoder.decode(BaseItemDto.self, from: data)
    }
}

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

nonisolated struct MirrorLocalLeafState: Sendable {
    let played: Set<String>
    let inProgress: Set<String>
    let known: Set<String>
}

nonisolated struct MirrorItemRecord: Sendable {
    let id: String
    let dto: Data
    let parentID: String?
    let libraryID: String?
    let seriesID: String?
    let seasonID: String?
    let itemType: String
    let name: String
    let originalTitle: String?
    let sortName: String
    let indexNumber: Int?
    let parentIndexNumber: Int?
    let productionYear: Int?
    let premiereDate: Double?
    let runtimeTicks: Int?
    let dateCreated: Double?
    let played: Bool
    let playbackPositionTicks: Int
    let playCount: Int
    let isFavorite: Bool
    let unplayedItemCount: Int?
    let primaryTag: String?
    let backdropTag: String?
    let thumbTag: String?
    let logoTag: String?
    let seriesPrimaryTag: String?
    let parentBackdropItemID: String?
    let parentBackdropTag: String?
    let parentThumbItemID: String?
    let parentThumbTag: String?
    let overview: String?
    let isVirtual: Bool
    let seriesName: String?
    let seriesStatus: String?
    let locationType: String?
    let path: String?
    let lastPlayedDate: Double?
    let resumeRank: Int?
    let nextUpRank: Int?

    init?(
        dto item: BaseItemDto,
        libraryID: String? = nil,
        flattenParentTo: String? = nil,
        resumeRank: Int? = nil,
        nextUpRank: Int? = nil
    ) {
        guard let itemID = item.id, !itemID.isEmpty else { return nil }
        guard let encoded = try? MirrorJSON.encode(item) else { return nil }

        id = itemID
        dto = encoded
        parentID = flattenParentTo ?? item.parentID
        self.libraryID = libraryID
        seriesID = item.seriesID
        seasonID = item.seasonID
        itemType = item.type?.rawValue ?? ""
        name = item.name ?? ""
        originalTitle = item.originalTitle
        sortName = item.sortName ?? item.name ?? ""
        indexNumber = item.indexNumber
        parentIndexNumber = item.parentIndexNumber
        productionYear = item.productionYear
        premiereDate = item.premiereDate?.timeIntervalSince1970
        runtimeTicks = item.runTimeTicks
        dateCreated = item.dateCreated?.timeIntervalSince1970
        let userData = item.userData
        played = userData?.isPlayed == true
        playbackPositionTicks = userData?.playbackPositionTicks ?? 0
        playCount = userData?.playCount ?? 0
        isFavorite = userData?.isFavorite == true
        unplayedItemCount = userData?.unplayedItemCount
        primaryTag = item.imageTags?["Primary"]
        backdropTag = item.backdropImageTags?.first ?? item.parentBackdropImageTags?.first
        thumbTag = item.imageTags?["Thumb"] ?? item.parentThumbImageTag
        logoTag = item.imageTags?["Logo"] ?? item.parentLogoImageTag
        seriesPrimaryTag = item.seriesPrimaryImageTag ?? item.parentPrimaryImageTag
        parentBackdropItemID = item.parentBackdropItemID
        parentBackdropTag = item.parentBackdropImageTags?.first
        parentThumbItemID = item.parentThumbItemID
        parentThumbTag = item.parentThumbImageTag
        overview = item.overview
        isVirtual = item.locationType == .virtual
        seriesName = item.seriesName
        seriesStatus = item.status
        locationType = item.locationType?.rawValue
        path = item.path
        lastPlayedDate = userData?.lastPlayedDate?.timeIntervalSince1970
        self.resumeRank = resumeRank
        self.nextUpRank = nextUpRank
    }
}

nonisolated struct MirrorLibraryRow: Sendable, Identifiable {
    let view: MirrorView
    let items: [BaseItemDto]

    var id: String { view.id }
}

nonisolated struct MirrorHomeSnapshot: Sendable {
    let continueWatching: [BaseItemDto]
    let libraryRows: [MirrorLibraryRow]

    var isEmpty: Bool {
        continueWatching.isEmpty && libraryRows.isEmpty
    }
}

nonisolated enum MirrorWatchFilter: String, Sendable {
    case all
    case unwatched
    case inProgress
    case watched
}

nonisolated struct MirrorLibraryPageQuery: Sendable {
    enum Scope: Sendable {
        case library(id: String, collectionType: String?)
        case favorites(type: String)
    }

    let scope: Scope
    let watchFilter: MirrorWatchFilter
    let locationTypes: [String]?
    let cursorSortName: String?
    let cursorID: String?
    let limit: Int
}

nonisolated struct MirrorLibraryPage: Sendable {
    let items: [BaseItemDto]
    let hasMore: Bool
    let totalCount: Int?
}

nonisolated struct MirrorUserDataColumns: Equatable, Sendable {
    let played: Int
    let playbackPositionTicks: Int
    let playCount: Int
    let isFavorite: Int
    let unplayedItemCount: Int?
    let lastPlayedDate: Double?

    init(row: Row) {
        played = row["played"]
        playbackPositionTicks = row["playback_position_ticks"]
        playCount = row["play_count"]
        isFavorite = row["is_favorite"]
        unplayedItemCount = row["unplayed_item_count"]
        lastPlayedDate = row["last_played_date"]
    }
}

nonisolated struct MirrorChange: Sendable {
    enum Kind: Sendable {
        case views
        case continueWatching
        case library(String)
        case favorites
        case items
    }

    let kind: Kind
    let revision: Int
}
