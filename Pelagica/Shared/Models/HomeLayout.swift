//
//  HomeLayout.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

struct SectionItemsConfig {
    var sortBy: [ItemSortBy]?
    var libraryID: String?
    var types: [BaseItemKind]?
    var genres: [String]?
    var tags: [String]?
    var sortOrder: JellyfinAPI.SortOrder?
    var limit: Int?
    var isFavorite: Bool?
    var isUnplayed: Bool?
}

enum DetailField {
    case releaseYear
    case releaseYearAndMonth
    case releaseDate
    case communityRating
    case playDuration
    case playEnd
    case seasonCount
    case episodeCount
    case ageRating
    case artist
    case trackCount
}

enum ContinueWatchingTitleLine {
    case itemTitle
    case parentTitle
    case itemTitleWithEpisodeInfo
}

enum ContinueWatchingDetailLine {
    case progressPercentage
    case timeRemaining
    case episodeInfo
    case endsAt
    case parentTitle
    case none
}

enum CollectionSortOption {
    case premiereDateAsc
    case premiereDateDesc
    case random
}

struct MediaBarSection {
    var title: String?
    var items: SectionItemsConfig?
    var showFavoriteButton: Bool?
}

struct ItemsSection {
    var title: String?
    var items: SectionItemsConfig?
    var detailFields: [DetailField]?
    var useThumbImage: Bool?
    /// Only applies together with `useThumbImage`
    var autoPlayTrailers: Bool?
}

struct ContinueWatchingSection {
    var title: String?
    var titleLine: ContinueWatchingTitleLine?
    var detailLine: [ContinueWatchingDetailLine]?
    var limit: Int?
    var useSeriesImage: Bool?
}

struct NextUpSection {
    var title: String?
    var titleLine: ContinueWatchingTitleLine?
    var detailLine: [ContinueWatchingDetailLine]?
    var limit: Int?
    var useSeriesImage: Bool?
}

struct ResumeSection {
    var title: String?
    var titleLine: ContinueWatchingTitleLine?
    var detailLine: [ContinueWatchingDetailLine]?
    var limit: Int?
    var useSeriesImage: Bool?
}

struct LibrariesSection {
    var title: String?
}

enum HomeScreenSection {
    case mediaBar(MediaBarSection)
    case items(ItemsSection)
    case continueWatching(ContinueWatchingSection)
    case nextUp(NextUpSection)
    case resume(ResumeSection)
    case libraries(LibrariesSection)
    /// One row per library on the server.
    case libraryRows
}

/// The home screen rows, fixed in code.
enum HomeLayout {
    static let sections: [HomeScreenSection] = [
        .mediaBar(MediaBarSection(
            items: SectionItemsConfig(sortBy: [.random], types: [.movie, .series]),
            showFavoriteButton: true
        )),
        .continueWatching(ContinueWatchingSection(
            title: "Continue Watching",
            titleLine: .itemTitleWithEpisodeInfo,
            detailLine: [.timeRemaining],
            limit: 20
        )),
        .items(ItemsSection(
            title: "Favorites",
            items: SectionItemsConfig(limit: 10, isFavorite: true)
        )),
        .libraryRows,
    ]
}
