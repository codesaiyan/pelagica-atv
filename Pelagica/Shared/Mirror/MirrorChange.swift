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
    }

    let kind: Kind
    let revision: Int
}
