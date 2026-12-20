//
//  FavoritesSeeAllRoute.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// Route for the "See All" card of a favorites row.
struct FavoritesSeeAllRoute: Hashable {
    let title: String
    /// Raw value, since `BaseItemKind` is not `Hashable`.
    let type: String
}
