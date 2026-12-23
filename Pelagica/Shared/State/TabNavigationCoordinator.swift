//
//  TabNavigationCoordinator.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Observation
import SwiftUI

@MainActor
@Observable
final class TabNavigationCoordinator {
    var selectedTab: MainTab = .home

    var homePath = NavigationPath()
    var favoritesPath = NavigationPath()
    var searchPath = NavigationPath()
    var settingsPath = NavigationPath()

    var playbackTarget: PlaybackTarget?

    /// Choosing the tab that is already open goes back to that tab's root, as a tab bar does.
    /// Without it a pushed page stays under the tab bar, Menu finds nothing to pop there and the
    /// app quits.
    func popToRoot(_ tab: MainTab) {
        switch tab {
        case .home: homePath = NavigationPath()
        case .favorites: favoritesPath = NavigationPath()
        case .search: searchPath = NavigationPath()
        case .settings: settingsPath = NavigationPath()
        }
    }

    /// Whether the open tab has a page pushed over its root.
    var hasPushedPage: Bool {
        switch selectedTab {
        case .home: !homePath.isEmpty
        case .favorites: !favoritesPath.isEmpty
        case .search: !searchPath.isEmpty
        case .settings: !settingsPath.isEmpty
        }
    }

    /// Pops the open tab's top page. Returns false when the tab is at its root.
    @discardableResult
    func popCurrentPath() -> Bool {
        switch selectedTab {
        case .home:
            guard !homePath.isEmpty else { return false }
            homePath.removeLast()
        case .favorites:
            guard !favoritesPath.isEmpty else { return false }
            favoritesPath.removeLast()
        case .search:
            guard !searchPath.isEmpty else { return false }
            searchPath.removeLast()
        case .settings:
            guard !settingsPath.isEmpty else { return false }
            settingsPath.removeLast()
        }
        return true
    }

    /// Opens an item from a card, on the path of the tab the card is drawn in.
    func openItem(_ item: BaseItemDto) {
        let route = ItemDetailRoute(item: item)
        switch selectedTab {
        case .favorites:
            favoritesPath.append(route)
        case .search:
            searchPath.append(route)
        default:
            homePath.append(route)
        }
    }

    func openPerson(id: String, name: String?) {
        let route = PersonDetailRoute(id: id, name: name)
        switch selectedTab {
        case .favorites:
            favoritesPath.append(route)
        case .search:
            searchPath.append(route)
        default:
            homePath.append(route)
        }
    }
}
