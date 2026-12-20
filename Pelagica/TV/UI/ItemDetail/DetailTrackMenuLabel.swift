//
//  DetailTrackMenuLabel.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailTrackMenuLabel: View {
    let track: DetailTrack
    let isSelected: Bool

    var body: some View {
        Label(track.displayTitle, systemImage: isSelected ? "checkmark" : "circle")
        if let secondaryTitle = track.secondaryTitle {
            Text(verbatim: secondaryTitle)
        }
    }
}
