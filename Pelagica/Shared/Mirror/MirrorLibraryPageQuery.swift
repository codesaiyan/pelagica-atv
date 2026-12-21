//
//  MirrorLibraryPageQuery.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorLibraryPageQuery: Sendable {
    enum Scope: Equatable, Sendable {
        case library(id: String, collectionType: String?)
        case favorites(type: String)
    }

    let scope: Scope
    let watchFilter: MirrorWatchFilter
    let locationTypes: [String]?
    let cursorSortName: String?
    let cursorID: String?
    let limit: Int
}
