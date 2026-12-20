//
//  HomeCardCenters.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

@MainActor
final class HomeCardCenters {
    private var centers: [HomeCardFocus: CGFloat] = [:]

    func center(for id: HomeCardFocus) -> CGFloat? {
        centers[id]
    }

    func setCenter(_ center: CGFloat, for id: HomeCardFocus) {
        centers[id] = center
    }
}
