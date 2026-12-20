//
//  HomeCardCenterRecorder.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeCardCenterRecorder: ViewModifier {
    let id: HomeCardFocus
    let centers: HomeCardCenters

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).midX
        } action: { center in
            centers.setCenter(center, for: id)
        }
    }
}
