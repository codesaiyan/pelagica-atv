//
//  HomeSlot.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

nonisolated struct HomeSlot: Identifiable {
    enum SkeletonKind {
        case poster
        case landscape
    }

    let id = UUID()
    var rows: IdentifiedArrayOf<HomeRow> = []
    var isLoading = true
    var skeletonKind: SkeletonKind = .poster
    var title: String?
}
