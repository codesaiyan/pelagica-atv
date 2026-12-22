//
//  PlaybackSession+SubtitleDeletion.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

extension PlaybackSession {

    // MARK: Hold-to-delete external subtitles

    func requestSubtitleDeletion(streamIndex: Int) {
        subtitleDeleteState = .confirm(streamIndex: streamIndex)
    }

    func dismissSubtitleDeletionPrompt() {
        if case .deleting = subtitleDeleteState { return }
        subtitleDeleteState = .hidden
    }

    func confirmSubtitleDeletion() {
        guard case let .confirm(streamIndex) = subtitleDeleteState else {
            if case .error = subtitleDeleteState { subtitleDeleteState = .hidden }
            return
        }
        subtitleDeleteState = .deleting
        Task { [weak self] in await self?.performSubtitleDeletion(streamIndex: streamIndex) }
    }

    /// Clears a primary or secondary pick that points at the row being deleted.
    func clearActiveSubtitleSelection(ifDeleted streamIndex: Int) {
        if selectedSubtitleStreamIndex == streamIndex { selectSubtitleTrack(nil) }
        if selectedSecondarySubtitleStreamIndex == streamIndex { clearSecondarySubtitle() }
    }

    private func performSubtitleDeletion(streamIndex: Int) async {
        guard let itemID = currentItem.id, let client else {
            subtitleDeleteState = .error(Strings.Player.subtitleDeleteFailed)
            return
        }
        clearActiveSubtitleSelection(ifDeleted: streamIndex)
        let sourceID = currentMediaSourceID
        do {
            try await SubtitleSearchService.delete(itemID: itemID, index: streamIndex, client: client)
        } catch {
            guard currentItem.id == itemID else { return }
            subtitleDeleteState = .error(Strings.Player.subtitleDeleteFailed)
            return
        }
        let source: MediaSourceInfo?
        do {
            source = try await SubtitleSearchService.mediaSource(
                itemID: itemID,
                mediaSourceID: sourceID,
                userID: userID,
                client: client
            )
        } catch {
            source = nil
        }
        guard currentItem.id == itemID else { return }
        let streams = source?.mediaStreams?.filter { $0.type == .subtitle && $0.index != streamIndex }
            ?? subtitleStreams.filter { $0.index != streamIndex }
        adoptRefreshedSubtitles(streams, source: source, removing: streamIndex)
        subtitleDeleteState = .hidden
    }
}
