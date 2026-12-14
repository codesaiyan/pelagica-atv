//
//  HomeLayout.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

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
    var showFavoriteButton: Bool?
}

struct ContinueWatchingSection {
    var title: String?
    var titleLine: ContinueWatchingTitleLine?
    var detailLine: [ContinueWatchingDetailLine]?
    var limit: Int?
}

enum HomeScreenSection {
    case mediaBar(MediaBarSection)
    case continueWatching(ContinueWatchingSection)
    /// One row per library on the server.
    case libraryRows
}

/// The home screen rows, fixed in code.
enum HomeLayout {
    static let sections: [HomeScreenSection] = [
        .mediaBar(MediaBarSection(showFavoriteButton: true)),
        .continueWatching(ContinueWatchingSection(
            title: "Continue Watching",
            titleLine: .itemTitleWithEpisodeInfo,
            detailLine: [.timeRemaining],
            limit: 20
        )),
        .libraryRows,
    ]
}
