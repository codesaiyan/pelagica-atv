//
//  HomeSeeAllRoute.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// Route for the "See All" card on a home row.
struct HomeSeeAllRoute: Hashable {
    let title: String
    let libraryID: String
    /// Raw value, since `CollectionType` is not `Hashable`.
    let collectionType: String
}
