//
//  PlaybackSession+SubtitleSearch.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

extension PlaybackSession {

    /// VOD Jellyfin sessions offer remote subtitle search. The server answers with a provider
    /// error when no subtitle provider is installed.
    var supportsSubtitleSearch: Bool { true }

    // MARK: Search

    func presentSubtitleSearch() {
        guard currentItem.id != nil, client != nil else { return }
        subtitleSearchLanguage = SubtitleSearchLanguages.seed(preferred: nil, locale: Locale.current)
        subtitleSearchVisible = true
        Task { [weak self] in await self?.searchRemoteSubtitles() }
    }

    func dismissSubtitleSearch() {
        subtitleSearchGeneration += 1
        subtitleSearchVisible = false
        subtitleSearchState = .idle
    }

    func setSubtitleSearchLanguage(_ code: String) {
        guard code != subtitleSearchLanguage else { return }
        subtitleSearchLanguage = code
        Task { [weak self] in await self?.searchRemoteSubtitles() }
    }

    func searchRemoteSubtitles() async {
        subtitleSearchState = .loading
        subtitleSearchGeneration += 1
        let generation = subtitleSearchGeneration
        guard let itemID = currentItem.id, let client else { return }
        let language = subtitleSearchLanguage
        do {
            let raw = try await SubtitleSearchService.search(
                itemID: itemID,
                language: language,
                client: client
            )
            // Drop a result from an older search or from an item the player has left.
            guard generation == subtitleSearchGeneration, currentItem.id == itemID else { return }
            let results = SubtitleSearch.sorted(raw)
            subtitleSearchState = results.isEmpty ? .empty : .results(results)
        } catch {
            guard generation == subtitleSearchGeneration, currentItem.id == itemID else { return }
            subtitleSearchState = .error(Strings.Player.subtitleSearchError)
        }
    }

    // MARK: Download

    func downloadRemoteSubtitle(_ info: RemoteSubtitleInfo) async {
        guard
            let itemID = currentItem.id,
            let client,
            let subtitleID = info.id
        else {
            subtitleSearchState = .error(Strings.Player.subtitleSearchDownloadFailed)
            return
        }
        subtitleSearchState = .downloading(id: subtitleID)
        // External subtitle streams are never deduped; their signatures, not their indices, are
        // the "before" snapshot for spotting the newly attached stream after a renumbering.
        let before = SubtitleStreamMapping.externalSignatures(in: subtitleStreams)
        let sourceID = currentMediaSourceID
        do {
            try await SubtitleSearchService.download(
                itemID: itemID,
                subtitleID: subtitleID,
                client: client
            )
        } catch {
            guard currentItem.id == itemID else { return }
            subtitleSearchState = .error(Strings.Player.subtitleSearchDownloadFailed)
            return
        }
        await applyNewlyAttachedSubtitle(info: info, before: before, itemID: itemID, sourceID: sourceID)
    }

    /// Re-checks a timed-out download without issuing it again. Backs "Try again".
    func retryTimedOutSubtitleDownload() async {
        guard case let .downloadTimedOut(info, before, _) = subtitleSearchState,
              let itemID = currentItem.id
        else { return }
        subtitleSearchState = .downloading(id: info.id ?? "")
        await applyNewlyAttachedSubtitle(
            info: info,
            before: before,
            itemID: itemID,
            sourceID: currentMediaSourceID
        )
    }

    /// Polls PlaybackInfo up to 5 times for an external subtitle not in `before`. A slow CDN can
    /// attach the file seconds after the request returns, so a miss parks in `.downloadTimedOut`
    /// and "Try again" re-checks without re-issuing the download. Per-attempt errors read as pending.
    private func applyNewlyAttachedSubtitle(
        info: RemoteSubtitleInfo,
        before: [SubtitleStreamSignature],
        itemID: String,
        sourceID: String?
    ) async {
        var newStream: MediaStream?
        for attempt in 0..<5 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(600)) }
            guard currentItem.id == itemID, let client else { return }
            do {
                guard let source = try await SubtitleSearchService.mediaSource(
                    itemID: itemID,
                    mediaSourceID: sourceID,
                    userID: userID,
                    client: client
                ) else { continue }
                guard currentItem.id == itemID else { return }
                let refreshed = (source.mediaStreams ?? []).filter { $0.type == .subtitle }
                if let added = SubtitleStreamMapping.newlyAttached(before: before, after: refreshed) {
                    adoptRefreshedSubtitles(refreshed, source: source)
                    newStream = added
                    break
                }
            } catch {
                continue
            }
        }
        guard let applied = newStream else {
            subtitleSearchState = .downloadTimedOut(
                info: info,
                before: before,
                message: Strings.Player.subtitleSearchDownloadPending
            )
            return
        }
        selectSubtitleTrack(applied)
        dismissSubtitleSearch()
    }

    // MARK: Refreshed streams

    /// Takes a fresh subtitle stream list after the server added or removed a subtitle. Jellyfin
    /// renumbers streams, so the active picks are re-keyed by stream signature. Sidecar URLs carry
    /// the stream index, so the engine's external tracks are dropped and the picks re-applied.
    func adoptRefreshedSubtitles(
        _ streams: [MediaStream],
        source: MediaSourceInfo?,
        removing removedIndex: Int? = nil
    ) {
        let old = subtitleStreams.filter { $0.index != removedIndex }
        selectedSubtitleStreamIndex = SubtitleStreamMapping.remappedIndex(
            selectedSubtitleStreamIndex,
            old: old,
            new: streams
        )
        selectedSecondarySubtitleStreamIndex = SubtitleStreamMapping.remappedIndex(
            selectedSecondarySubtitleStreamIndex,
            old: old,
            new: streams
        )
        burnedInSubtitleStreamIndex = SubtitleStreamMapping.remappedIndex(
            burnedInSubtitleStreamIndex,
            old: old,
            new: streams
        )
        subtitleStreams = streams
        if let source { currentMediaSource = source }
        controller.embeddedSubtitleStreams = streams.filter { $0.isExternal != true }
        controller.removeAllExternalSubtitles()
        let primary = subtitleStreams.first { $0.index == selectedSubtitleStreamIndex }
        controller.selectSubtitle(subtitleSelection(for: primary))
        applySelectedSecondarySubtitle()
    }
}
