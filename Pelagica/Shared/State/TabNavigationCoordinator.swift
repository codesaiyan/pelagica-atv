//
//  TabNavigationCoordinator.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI
import SwiftUI

enum MainTab: Hashable {
    case home
    case favorites
    case search
    case settings
}

@MainActor
final class TabNavigationCoordinator: ObservableObject {
    @Published var selectedTab: MainTab = .home

    @Published var homePath = NavigationPath()
    @Published var favoritesPath = NavigationPath()
    @Published var searchPath = NavigationPath()

    @Published var pendingSearchQuery: String?
    @Published var playbackTarget: PlaybackTarget?

    // MARK: - Deep links

    func open(_ link: DeepLink, appState: AppState) async {
        switch link {
        case .tab(let tab):
            select(tab)

        case .search(let query):
            selectedTab = .search
            searchPath = NavigationPath()
            pendingSearchQuery = query

        case .item(let id):
            // The type decides which page opens, so look the item up first
            let item = await fetchItem(id, appState: appState) ?? BaseItemDto(id: id)
            push(ItemDetailRoute(item: item))

        case .person(let id):
            push(PersonDetailRoute(id: id, name: nil))

        case .library(let id):
            let library = await fetchItem(id, appState: appState) ?? BaseItemDto(id: id)
            push(ItemDetailRoute(item: library))

        case .play(let id):
            guard let item = await fetchItem(id, appState: appState) else {
                push(ItemDetailRoute(item: BaseItemDto(id: id)))
                return
            }
            if item.isFolder == true {
                push(ItemDetailRoute(item: item))
            } else {
                playbackTarget = PlaybackTarget(item: item, startTicks: item.userData?.playbackPositionTicks ?? 0)
            }
        }
    }

    private func select(_ tab: MainTab) {
        selectedTab = tab
    }

    /// Choosing the tab that is already open goes back to that tab's root, as a tab bar does.
    /// Without it a pushed page stays under the tab bar, Menu finds nothing to pop there and the
    /// app quits.
    func popToRoot(_ tab: MainTab) {
        switch tab {
        case .home: homePath = NavigationPath()
        case .favorites: favoritesPath = NavigationPath()
        case .search: searchPath = NavigationPath()
        case .settings: break
        }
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

    private func push<Route: Hashable>(_ route: Route) {
        var path = NavigationPath()
        path.append(route)
        selectedTab = .home
        homePath = path
    }

    private func fetchItem(_ id: String, appState: AppState) async -> BaseItemDto? {
        guard let client = appState.client else { return nil }
        return try? await client.send(Paths.getItem(itemID: id, userID: appState.currentUser?.id)).value
    }
}
