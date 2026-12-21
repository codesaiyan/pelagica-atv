//
//  PlaybackSession+SecondarySubtitles.swift
//  Pelagica
//

import AetherEngine
import Foundation
import JellyfinAPI

extension PlaybackSession {

    var secondarySubtitleCandidates: [MediaStream] {
        SubtitleStreamMapping.candidates(
            streams: subtitleStreams,
            primaryIndex: selectedSubtitleStreamIndex
        )
    }

    var showsSecondarySubtitleMenu: Bool {
        !secondarySubtitleCandidates.isEmpty || selectedSecondarySubtitleStreamIndex != nil
    }

    var secondarySubtitleCues: [SubtitleCue] { controller.secondarySubtitleCues }
    var secondaryMaxCueSpan: TimeInterval { controller.secondaryMaxCueSpan }
    var isLoadingSecondarySubtitles: Bool { controller.isLoadingSecondarySubtitles }

    func selectSecondarySubtitleTrack(_ stream: MediaStream?) {
        if let stream {
            guard
                stream.index != selectedSubtitleStreamIndex,
                SubtitleStreamMapping.isText(stream)
            else {
                clearSecondarySubtitle()
                return
            }
        }
        guard stream?.index != selectedSecondarySubtitleStreamIndex else { return }
        selectedSecondarySubtitleStreamIndex = stream?.index
        controller.selectSecondarySubtitle(secondarySelection(for: stream))
    }

    func clearSecondarySubtitle() {
        selectedSecondarySubtitleStreamIndex = nil
        controller.selectSecondarySubtitle(.off)
    }

    func clearSecondaryIfConflicts() {
        guard
            let secondary = selectedSecondarySubtitleStreamIndex,
            secondary == selectedSubtitleStreamIndex
        else { return }
        clearSecondarySubtitle()
    }

    func secondarySelection(for stream: MediaStream?) -> PlayerEngineController.SecondarySubtitleSelection {
        guard let stream, stream.index != selectedSubtitleStreamIndex,
              SubtitleStreamMapping.isText(stream) else { return .off }
        // A secondary track never burns in: a sidecar is used for external files and transcodes.
        if !isTranscoded, stream.isExternal != true {
            return .embedded(stream)
        }
        guard let url = externalSubtitleURL(for: stream) else { return .off }
        return .external(stream, url)
    }

    func applySelectedSecondarySubtitle() {
        guard let index = selectedSecondarySubtitleStreamIndex else { return }
        let resolved = SubtitleStreamMapping.resolvedSecondary(
            selected: index,
            streams: subtitleStreams,
            primaryIndex: selectedSubtitleStreamIndex
        )
        selectedSecondarySubtitleStreamIndex = resolved
        let stream = resolved.flatMap { index in subtitleStreams.first { $0.index == index } }
        controller.selectSecondarySubtitle(
            resolved == nil ? .off : secondarySelection(for: stream)
        )
    }
}
