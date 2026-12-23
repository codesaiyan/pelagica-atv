//
//  MainTab.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Observation
import SwiftUI

enum MainTab: Hashable {
    case home
    case favorites
    case search
    case settings

    var title: String {
        switch self {
        case .home: Strings.Home.title
        case .favorites: Strings.Favorites.title
        case .search: Strings.Common.search
        case .settings: Strings.Settings.title
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house.fill"
        case .favorites: "bookmark.fill"
        case .search: "magnifyingglass"
        case .settings: "gearshape"
        }
    }
}
