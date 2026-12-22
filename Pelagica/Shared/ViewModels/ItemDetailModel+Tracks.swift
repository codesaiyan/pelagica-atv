//
//  ItemDetailModel+Tracks.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI

extension ItemDetailModel {

    // MARK: - Version and track selection

    var selectedVersion: MediaSourceInfo? {
        guard let selectedVersionID else { return nil }
        return versions.first { $0.id?.caseInsensitiveCompare(selectedVersionID) == .orderedSame }
    }

    var automaticVersion: MediaSourceInfo? {
        guard let automaticVersionID else { return nil }
        return versions.first { $0.id?.caseInsensitiveCompare(automaticVersionID) == .orderedSame }
    }

    var versionLabels: [String] {
        DetailVersionLabels.labels(for: versions)
    }

    var versionTitle: String {
        guard let selectedVersion else { return DetailStrings.version }
        let badges = selectedVersion.detailBadgeLabels
        return badges.isEmpty ? selectedVersion.detailShortLabel : badges.joined(separator: " · ")
    }

    var selectedAudioTrackTitle: String? {
        if let index = selectedAudioStreamIndex, let selected = audioTracks[id: index] {
            return selected.displayTitle
        }
        return audioTracks.first?.displayTitle
    }

    var selectedSubtitleTrackTitle: String {
        selectedSubtitleStreamIndex.flatMap { subtitleTracks[id: $0] }?.displayTitle ?? DetailStrings.off
    }

    func heroBadges(for media: BaseItemDto) -> [String] {
        if trackItemID == media.id, let selectedVersion {
            return selectedVersion.detailBadgeLabels
        }
        if let resolution = media.mediaSources?.first?.detailResolutionLabel {
            return [resolution]
        }
        return []
    }

    func loadTracks(for media: BaseItemDto, force: Bool = false) async {
        guard let id = media.id else { return }
        if !force, trackItemID == id, tracksLoaded {
            return
        }
        requestedTrackItemID = id
        isLoadingTracks = true
        defer {
            if requestedTrackItemID == id {
                isLoadingTracks = false
            }
        }

        do {
            let full: BaseItemDto
            if let sources = media.mediaSources, !sources.isEmpty {
                full = media
            } else {
                guard let client else { return }
                full = try await client.send(Paths.getItem(itemID: id, userID: userID)).value
            }
            guard requestedTrackItemID == id, !Task.isCancelled else { return }
            applyTracks(from: full)
        } catch {
            guard requestedTrackItemID == id else { return }
            // Leave the pickers hidden when the streams cannot be read.
            trackItemID = id
            trackMediaItem = media
            tracksLoaded = false
            versions = media.mediaSources ?? []
            automaticVersionID = defaultVersion(in: versions)?.id
            selectedVersionID = automaticVersionID
            hasVersionPreference = false
            audioTracks = []
            subtitleTracks = []
            selectedAudioStreamIndex = nil
            selectedSubtitleStreamIndex = nil
        }
    }

    func applyTracks(from full: BaseItemDto) {
        trackItemID = full.id
        trackMediaItem = full
        tracksLoaded = true
        versions = full.mediaSources ?? []
        automaticVersionID = defaultVersion(in: versions)?.id
        selectedVersionID = automaticVersionID
        hasVersionPreference = false
        if let source = selectedVersion ?? versions.first {
            applyStreamDefaults(for: source, item: full)
        } else {
            audioTracks = []
            subtitleTracks = []
            selectedAudioStreamIndex = nil
            selectedSubtitleStreamIndex = nil
        }
    }

    func defaultVersion(in sources: [MediaSourceInfo]) -> MediaSourceInfo? {
        sources.first(where: { $0.isSupportsDirectPlay == true }) ?? sources.first
    }

    func applyStreamDefaults(for source: MediaSourceInfo, item: BaseItemDto, applyRemembered: Bool = true) {
        let streams = source.mediaStreams ?? []
        let audioStreams = TrackLanguage.englishAudio(in: streams)
        let subtitleStreams = TrackLanguage.englishSubtitles(in: streams)
        audioTracks = IdentifiedArray(deduplicating: audioStreams.compactMap(DetailTrack.init(stream:)))
        subtitleTracks = IdentifiedArray(deduplicating: subtitleStreams.compactMap(DetailTrack.init(stream:)))

        let validAudio = Set(audioTracks.map(\.id))
        let validSubtitles = Set(subtitleTracks.map(\.id))
        let serverAudio = source.defaultAudioStreamIndex.flatMap { validAudio.contains($0) ? $0 : nil }
            ?? audioTracks.first(where: \.isDefault)?.id
            ?? audioTracks.first?.id
        let serverSubtitle = source.defaultSubtitleStreamIndex.flatMap { validSubtitles.contains($0) ? $0 : nil }

        selectedAudioStreamIndex = serverAudio
        selectedSubtitleStreamIndex = serverSubtitle

        guard applyRemembered,
              let prefs = TrackPreferences(userID: userID)
        else { return }
        let remembered = prefs.resolve(for: item, audioStreams: audioStreams, subtitleStreams: subtitleStreams)

        if let audioIndex = remembered.audioIndex, validAudio.contains(audioIndex) {
            selectedAudioStreamIndex = audioIndex
        }
        switch remembered.subtitle {
        case .off:
            selectedSubtitleStreamIndex = nil
        case let .stream(index):
            if validSubtitles.contains(index) {
                selectedSubtitleStreamIndex = index
            }
        case nil:
            break
        }
    }

    func selectVersion(id: String?) async {
        let targetID = id ?? automaticVersionID
        guard let source = versions.first(where: {
            $0.id?.caseInsensitiveCompare(targetID ?? "") == .orderedSame
        }) else {
            return
        }
        let wasPreference = hasVersionPreference
        hasVersionPreference = id != nil
        guard source.id != selectedVersionID || wasPreference != hasVersionPreference else { return }
        selectedVersionID = source.id
        if let full = trackMediaItem {
            applyStreamDefaults(for: source, item: full)
        }
    }

    func selectAudioTrack(_ track: DetailTrack) {
        guard selectedAudioStreamIndex != track.id else { return }
        selectedAudioStreamIndex = track.id
        if let item = trackMediaItem,
           let stream = item.mediaSources?.flatMap { $0.mediaStreams ?? [] }.first(where: { $0.index == track.id }) {
            TrackPreferences(userID: userID)?.rememberAudio(stream, for: item)
        }
    }

    func selectSubtitleTrack(_ track: DetailTrack?) {
        guard selectedSubtitleStreamIndex != track?.id else { return }
        selectedSubtitleStreamIndex = track?.id
        guard let item = trackMediaItem else { return }
        let stream = track.flatMap { track in
            item.mediaSources?.flatMap { $0.mediaStreams ?? [] }.first(where: { $0.index == track.id })
        }
        TrackPreferences(userID: userID)?.rememberSubtitle(stream, for: item)
    }

}
