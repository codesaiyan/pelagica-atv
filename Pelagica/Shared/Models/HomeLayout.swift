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

struct RecentlyAddedSection {
    var title: String?
    var limit: Int?
    var libraryIDs: [String]?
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

struct GenresSection {
    var title: String?
    var limit: Int?
}

struct StudiosSection {
    var title: String?
    var limit: Int?
}

enum HomeScreenSection {
    case mediaBar(MediaBarSection)
    case recentlyAdded(RecentlyAddedSection)
    case items(ItemsSection)
    case continueWatching(ContinueWatchingSection)
    case nextUp(NextUpSection)
    case resume(ResumeSection)
    case libraries(LibrariesSection)
    case genres(GenresSection)
    case studios(StudiosSection)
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
        .items(ItemsSection(
            title: "Top Rated Anime",
            items: SectionItemsConfig(
                sortBy: [.communityRating],
                tags: ["Anime", "anime"],
                sortOrder: .descending,
                limit: 10,
            ),
            detailFields: [.communityRating]
        )),
        .items(ItemsSection(
            title: "Recently Released Anime",
            items: SectionItemsConfig(
                sortBy: [.premiereDate],
                tags: ["Anime", "anime"],
                sortOrder: .descending,
                limit: 10,
            ),
            detailFields: [.releaseYearAndMonth]
        )),
        .items(ItemsSection(
            title: "Recently Released Movies",
            items: SectionItemsConfig(
                sortBy: [.premiereDate],
                types: [.movie],
                sortOrder: .descending,
                limit: 10,
            ),
            detailFields: [.releaseYearAndMonth],
            useThumbImage: true,
            autoPlayTrailers: true,
        )),
        .recentlyAdded(RecentlyAddedSection(title: "Recently Added", limit: 20)),
    ]
}
