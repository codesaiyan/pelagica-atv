//
//  ItemDetailTrackPickers.swift
//  Pelagica
//
//  Version, audio and subtitle choices under the detail actions. Each pill
//  shows what will play and opens its own list; a pill only appears when there
//  is something to choose.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailTrackPickers: View {
    let model: ItemDetailModel

    var body: some View {
        if showsVersion || showsAudio || showsSubtitles {
            HStack(spacing: LayoutSpacing.regular) {
                if showsVersion {
                    pill(
                        title: model.versionTitle,
                        systemImage: "film.stack",
                        accessibilityLabel: DetailStrings.version
                    ) {
                        DetailVersionMenuItems(model: model)
                    }
                }
                if showsAudio, let audioTitle = model.selectedAudioTrackTitle {
                    pill(
                        title: audioTitle,
                        systemImage: "speaker.wave.2.fill",
                        accessibilityLabel: DetailStrings.audio
                    ) {
                        DetailAudioMenuItems(model: model)
                    }
                }
                if showsSubtitles {
                    pill(
                        title: model.selectedSubtitleTrackTitle,
                        systemImage: "captions.bubble.fill",
                        accessibilityLabel: DetailStrings.subtitles
                    ) {
                        DetailSubtitleMenuItems(model: model)
                    }
                }
            }
            .disabled(model.isLoadingTracks)
            // Full width so moving up from the right side of a rail below still lands on a pill.
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
    }

    private var showsVersion: Bool {
        model.versions.count > 1
    }

    private var showsAudio: Bool {
        model.audioTracks.count > 1
    }

    private var showsSubtitles: Bool {
        !model.subtitleTracks.isEmpty
    }

    private func pill(
        title: String,
        systemImage: String,
        accessibilityLabel: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Menu(content: content) {
            // Hierarchical styles, not the white theme tokens, so the content turns dark with the focused pill.
            HStack(spacing: LayoutSpacing.close) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                Text(verbatim: title)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.cardMetadata.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .font(.cardMetadata)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .menuIndicator(.hidden)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(verbatim: title))
    }
}
