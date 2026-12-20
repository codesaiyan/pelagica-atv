//
//  MirrorLibraryRow.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorLibraryRow: Sendable, Identifiable {
    let view: MirrorView
    let items: [BaseItemDto]

    var id: String { view.id }
}
