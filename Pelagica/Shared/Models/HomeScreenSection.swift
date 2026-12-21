//
//  HomeScreenSection.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated enum HomeScreenSection {
    case mediaBar(MediaBarSection)
    case continueWatching(ContinueWatchingSection)
    /// One row per library on the server.
    case libraryRows
}
