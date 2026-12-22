//
//  MirrorChange.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorChange: Sendable {
    enum Kind: Sendable {
        case views
        case continueWatching
        case library(String)
        case favorites
        case items

        /// Home shows Continue Watching and library rows, not favorites.
        var affectsHome: Bool {
            if case .favorites = self { return false }
            return true
        }
    }

    let kind: Kind
    let revision: Int
}
