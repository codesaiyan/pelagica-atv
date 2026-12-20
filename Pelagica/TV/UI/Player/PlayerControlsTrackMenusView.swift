//
//  PlayerControlsTrackMenusView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Round glass buttons in the tvOS system player style, beside the title.
struct PlayerControlsTrackMenusView: View {
    let audioStreams: [MediaStream]
    let subtitleStreams: [MediaStream]
    let playbackInfo: PlaybackInfoDetails?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    @Binding var showsPlaybackInfo: Bool
    let onTogglePanel: (PlayerControlsOverlay.TrackPanel) -> Void

    private static let buttonSize: CGFloat = 44

    var body: some View {
        HStack(spacing: LayoutSpacing.section) {
            if audioStreams.count > 1 {
                Button {
                    onTogglePanel(.audio)
                } label: {
                    Image(systemName: "waveform")
                        .frame(width: Self.buttonSize, height: Self.buttonSize)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Strings.Player.audiotracks)
                .focused(focusedField, equals: .audio)
            }

            if !subtitleStreams.isEmpty {
                Button {
                    onTogglePanel(.subtitles)
                } label: {
                    Image(systemName: "captions.bubble")
                        .frame(width: Self.buttonSize, height: Self.buttonSize)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Strings.Common.subtitles)
                .focused(focusedField, equals: .subtitles)
            }

            if playbackInfo != nil {
                Button {
                    showsPlaybackInfo.toggle()
                } label: {
                    Image(systemName: showsPlaybackInfo ? "info.circle.fill" : "info.circle")
                        .frame(width: Self.buttonSize, height: Self.buttonSize)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Strings.Player.playbackinfo)
                .focused(focusedField, equals: .playbackInfo)
            }
        }
        .font(.playerControlIcon)
        .focusSection()
    }
}
