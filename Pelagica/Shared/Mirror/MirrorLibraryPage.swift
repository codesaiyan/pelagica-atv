//
//  MirrorLibraryPage.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorLibraryPage: Sendable {
    let items: [BaseItemDto]
    let hasMore: Bool
    let totalCount: Int?
}
