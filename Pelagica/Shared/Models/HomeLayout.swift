//
//  HomeLayout.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// The home screen rows, fixed in code.
nonisolated enum HomeLayout {
    static let sections: [HomeScreenSection] = [
        .mediaBar(MediaBarSection(showFavoriteButton: true)),
        .continueWatching(ContinueWatchingSection(
            title: "Continue Watching",
            titleLine: .itemTitleWithEpisodeInfo,
            detailLine: [.timeRemaining],
            limit: 20
        )),
        .libraryRows
    ]
}
