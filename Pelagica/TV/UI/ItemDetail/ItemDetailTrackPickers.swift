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
    @ObservedObject var model: ItemDetailModel

    var body: some View {
        if showsVersion || showsAudio || showsSubtitles {
            HStack(spacing: 16) {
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
            HStack(spacing: 10) {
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

struct DetailVersionMenuItems: View {
    @ObservedObject var model: ItemDetailModel

    var body: some View {
        Button {
            Task { await model.selectVersion(id: nil) }
        } label: {
            Label(DetailStrings.automatic, systemImage: model.hasVersionPreference ? "circle" : "checkmark")
            if let automatic = model.automaticVersion {
                Text(DetailVersionLabels.label(for: automatic, among: model.versions))
            }
        }

        Divider()

        let labels = model.versionLabels
        ForEach(Array(model.versions.enumerated()), id: \.offset) { index, version in
            Button {
                guard let id = version.id else { return }
                Task { await model.selectVersion(id: id) }
            } label: {
                Label(labels[index], systemImage: isChecked(version) ? "checkmark" : "circle")
                if version.detailIsAvailable {
                    Text(version.detailVersionDetailLabel)
                } else {
                    Text(DetailStrings.fileUnavailable)
                }
            }
            .disabled(!version.detailIsAvailable)
        }
    }

    private func isChecked(_ version: MediaSourceInfo) -> Bool {
        guard model.hasVersionPreference else { return false }
        guard let selectedID = model.selectedVersionID else { return false }
        return version.id?.caseInsensitiveCompare(selectedID) == .orderedSame
    }
}

struct DetailAudioMenuItems: View {
    @ObservedObject var model: ItemDetailModel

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

struct DetailSubtitleMenuItems: View {
    @ObservedObject var model: ItemDetailModel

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
