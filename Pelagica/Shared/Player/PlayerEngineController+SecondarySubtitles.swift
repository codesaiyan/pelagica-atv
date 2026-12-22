//
//  PlayerEngineController+SecondarySubtitles.swift
//  Pelagica
//

import AetherEngine
import Combine
import Foundation
import JellyfinAPI

extension PlayerEngineController {

    // MARK: Engine observation

    func observeSubtitleEngine(_ engine: AetherEngine) {
        engine.clock.$sourceTime
            .sink { [weak self] time in
                guard let self, time != self.sourceSeconds else { return }
                self.sourceSeconds = time
                self.refreshSubtitleCues()
                self.refreshSecondarySubtitleCues()
            }
            .store(in: &observers)
        engine.$subtitleCues
            .sink { [weak self] cues in
                guard let self else { return }
                self.allSubtitleCues = cues
                // A new track: its longest cue has to be measured again.
                self.maxCueSpan = 0
                self.refreshSubtitleCues()
            }
            .store(in: &observers)
        engine.$secondarySubtitleCues
            .sink { [weak self] cues in
                guard let self else { return }
                self.allSecondarySubtitleCues = cues
                self.secondaryMaxCueSpan = 0
                self.refreshSecondarySubtitleCues()
            }
            .store(in: &observers)
        engine.$isSecondarySubtitleActive
            .sink { [weak self] active in
                guard let self else { return }
                self.isSecondarySubtitleActive = active
                if !active {
                    self.secondarySubtitleCues = []
                    self.secondaryMaxCueSpan = 0
                } else {
                    self.refreshSecondarySubtitleCues()
                }
            }
            .store(in: &observers)
        engine.$isLoadingSecondarySubtitles
            .sink { [weak self] loading in
                self?.isLoadingSecondarySubtitles = loading
            }
            .store(in: &observers)
    }

    // MARK: Secondary subtitles

    func refreshSecondarySubtitleCues() {
        guard engine != nil, isSecondarySubtitleActive else {
            if !secondarySubtitleCues.isEmpty { secondarySubtitleCues = [] }
            return
        }
        let all = allSecondarySubtitleCues
        guard !all.isEmpty else {
            if !secondarySubtitleCues.isEmpty { secondarySubtitleCues = [] }
            return
        }
        if secondaryMaxCueSpan == 0 {
            secondaryMaxCueSpan = SubtitleCuePolicy.maxSpan(
                in: all,
                startTime: \.startTime,
                endTime: \.endTime
            )
        }
        let result = SubtitleCuePolicy.activeCues(
            in: all,
            at: sourceSeconds,
            maxSpan: secondaryMaxCueSpan,
            startTime: \.startTime,
            endTime: \.endTime
        )
        let changed = result.count != secondarySubtitleCues.count
            || !zip(result, secondarySubtitleCues).allSatisfy { pair in pair.0.id == pair.1.id }
        guard changed else { return }
        secondarySubtitleCues = result
    }

    func selectSecondarySubtitle(_ selection: SecondarySubtitleSelection) {
        guard didApplyInitialTracks else {
            pendingSecondarySubtitle = selection
            hasPendingSecondarySubtitle = true
            return
        }
        applySecondarySubtitle(selection)
    }

    func applySecondarySubtitle(_ selection: SecondarySubtitleSelection) {
        guard let engine else { return }
        switch selection {
        case .off:
            engine.clearSecondarySubtitle()
        case let .embedded(stream):
            guard
                let position = embeddedSubtitleStreams.firstIndex(where: { $0.index == stream.index }),
                position < engine.subtitleTracks.count
            else {
                engine.clearSecondarySubtitle()
                return
            }
            engine.selectSecondarySubtitleTrack(index: engine.subtitleTracks[position].id)
        case let .external(stream, url):
            guard let id = registerExternalSubtitle(stream, url: url) else { return }
            engine.selectSecondarySubtitleTrack(index: id)
        }
    }

    /// Drops every registered sidecar track. After a server renumbering the cached URLs carry
    /// stale stream indices, so the active picks are re-applied against the fresh stream list.
    func removeAllExternalSubtitles() {
        if let engine {
            for id in externalSubtitleTrackIDs.values {
                engine.removeExternalSubtitleTrack(id: id)
            }
        }
        externalSubtitleTrackIDs = [:]
    }

    func registerExternalSubtitle(_ stream: MediaStream, url: URL) -> Int? {
        if let existing = externalSubtitleTrackIDs[url] { return existing }
        guard let engine else { return nil }
        let track = engine.addExternalSubtitleTrack(ExternalSubtitleTrack(
            url: url,
            name: stream.displayTitle,
            language: stream.language,
            isForced: stream.isForced == true,
            isHearingImpaired: stream.isHearingImpaired == true
        ))
        externalSubtitleTrackIDs[url] = track.id
        return track.id
    }
}
