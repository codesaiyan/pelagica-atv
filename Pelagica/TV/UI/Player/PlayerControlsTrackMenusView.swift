//
//  PlayerControlsTrackMenusView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct PlayerControlsTrackMenusView: View {
    let audioStreams: [MediaStream]
    let subtitleStreams: [MediaStream]
    let playbackInfo: PlaybackInfoDetails?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    @Binding var showsPlaybackInfo: Bool
    let onTogglePanel: (PlayerControlsOverlay.TrackPanel) -> Void

    var body: some View {
        HStack(spacing: 24) {
            if audioStreams.count > 1 {
                Button {
                    onTogglePanel(.audio)
                } label: {
                    Label(Strings.Player.audiotracks, systemImage: "waveform")
                }
                .focused(focusedField, equals: .audio)
            }

            if !subtitleStreams.isEmpty {
                Button {
                    onTogglePanel(.subtitles)
                } label: {
                    Label(Strings.Common.subtitles, systemImage: "captions.bubble")
                }
                .focused(focusedField, equals: .subtitles)
            }

            Spacer()

            if playbackInfo != nil {
                Button {
                    showsPlaybackInfo.toggle()
                } label: {
                    Image(systemName: showsPlaybackInfo ? "info.circle.fill" : "info.circle")
                }
                .focused(focusedField, equals: .playbackInfo)
            }
        }
        .font(.system(size: 24, weight: .semibold))
        .focusSection()
    }
}
