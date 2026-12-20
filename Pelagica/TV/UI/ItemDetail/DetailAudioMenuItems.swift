//
//  DetailAudioMenuItems.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailAudioMenuItems: View {
    let model: ItemDetailModel

    var body: some View {
        ForEach(model.audioTracks) { track in
            Button {
                model.selectAudioTrack(track)
            } label: {
                DetailTrackMenuLabel(track: track, isSelected: model.selectedAudioStreamIndex == track.id)
            }
        }
    }
}
