//
//  MirrorWatchFilter.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorWatchFilter: String, Sendable {
    case all
    case unwatched
    case inProgress
    case watched
}
