//
//  HomeSectionPolicy.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure rules for choosing Home sections and building their initial slots and rows.
nonisolated enum HomeSectionPolicy {
    static let defaultContinueLimit = 20
    static let supportedLibraryCollectionTypes: Set<CollectionType> = [.movies, .tvshows, .boxsets]
    static let libraryItemTypes: [CollectionType: [BaseItemKind]] = [
        .movies: [.movie],
        .tvshows: [.series],
        .boxsets: [.boxSet]
    ]

    static var contentSections: [HomeScreenSection] {
        HomeLayout.sections.filter { section in
            if case .mediaBar = section { return false }
            return true
        }
    }

    static func continueLimit(in sections: [HomeScreenSection]) -> Int {
        sections.lazy.compactMap { section -> Int? in
            guard case .continueWatching(let config) = section else { return nil }
            return config.limit.orDefaultLimit(defaultContinueLimit)
        }.first ?? defaultContinueLimit
    }

    static func showsProgress(_ section: HomeScreenSection) -> Bool {
        switch section {
        case .continueWatching:
            return true
        default:
            return false
        }
    }

    static func rowKind(for section: HomeScreenSection, calendar: Calendar) -> HomeRowKind? {
        switch section {
        case .continueWatching(let config):
            return .continueStyle(titleLine: config.titleLine, detailLines: config.detailLine)
        case .libraryRows:
            return .poster(detailText: HomeRowText.defaultDetailText(calendar: calendar))
        case .mediaBar:
            return nil
        }
    }

    static func skeletonKind(for section: HomeScreenSection) -> HomeSlot.SkeletonKind {
        switch section {
        case .continueWatching:
            return .landscape
        case .mediaBar, .libraryRows:
            return .poster
        }
    }

    static func placeholderTitle(for section: HomeScreenSection) -> String? {
        switch section {
        case .continueWatching(let config):
            return config.title.orDefault(Strings.Home.continueWatching)
        case .mediaBar, .libraryRows:
            return nil
        }
    }

    static func loadingSlots(for sections: [HomeScreenSection]) -> [HomeSlot] {
        sections.map { section in
            HomeSlot(
                skeletonKind: skeletonKind(for: section),
                title: placeholderTitle(for: section)
            )
        }
    }

    static func mediaBarSection(in sections: [HomeScreenSection]) -> MediaBarSection? {
        sections.compactMap { section -> MediaBarSection? in
            guard case .mediaBar(let mediaBar) = section else { return nil }
            return mediaBar
        }.first
    }

    static func continueWatchingTitle(for section: HomeScreenSection) -> String {
        guard case .continueWatching(let config) = section else {
            return Strings.Home.continueWatching
        }
        return config.title.orDefault(Strings.Home.continueWatching)
    }
}
