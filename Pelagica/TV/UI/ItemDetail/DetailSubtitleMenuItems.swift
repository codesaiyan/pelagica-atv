//
//  DetailSubtitleMenuItems.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailSubtitleMenuItems: View {
    let model: ItemDetailModel

    var body: some View {
        Button {
            model.selectSubtitleTrack(nil)
        } label: {
            Label(
                DetailStrings.off,
                systemImage: model.selectedSubtitleStreamIndex == nil ? "checkmark" : "circle"
            )
        }

        ForEach(model.subtitleTracks) { track in
            Button {
                model.selectSubtitleTrack(track)
            } label: {
                DetailTrackMenuLabel(track: track, isSelected: model.selectedSubtitleStreamIndex == track.id)
            }
        }
    }
}
