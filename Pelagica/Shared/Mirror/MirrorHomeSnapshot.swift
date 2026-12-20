//
//  MirrorHomeSnapshot.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorHomeSnapshot: Sendable {
    let continueWatching: [BaseItemDto]
    let libraryRows: [MirrorLibraryRow]

    var isEmpty: Bool {
        continueWatching.isEmpty && libraryRows.isEmpty
    }
}
