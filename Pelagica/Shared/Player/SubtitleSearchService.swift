//
//  SubtitleSearchService.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

/// Server calls for remote subtitle search, download and deletion, plus the PlaybackInfo refresh
/// that reads the updated stream list.
struct SubtitleSearchService {
    /// Remote subtitle search always asks for English.
    static let englishLanguage = "eng"

    static func search(
        itemID: String,
        client: JellyfinClient,
        retryDelay: Duration = .milliseconds(400),
        clock: any Clock<Duration> = ContinuousClock()
    ) async throws -> [RemoteSubtitleInfo] {
        do {
            return try await client.send(
                Paths.searchRemoteSubtitles(itemID: itemID, language: englishLanguage)
            ).value
        } catch {
            // The provider can cold-start and time out on a session's first query.
            try await clock.sleep(for: retryDelay)
            return try await client.send(
                Paths.searchRemoteSubtitles(itemID: itemID, language: englishLanguage)
            ).value
        }
    }

    static func download(itemID: String, subtitleID: String, client: JellyfinClient) async throws {
        _ = try await client.send(Paths.downloadRemoteSubtitles(itemID: itemID, subtitleID: subtitleID))
    }

    static func delete(itemID: String, index: Int, client: JellyfinClient) async throws {
        _ = try await client.send(Paths.deleteSubtitle(itemID: itemID, index: index))
    }

    /// Asks PlaybackInfo again for the current source. The server attaches a downloaded subtitle
    /// and renumbers streams after a deletion in this answer.
    static func mediaSource(
        itemID: String,
        mediaSourceID: String?,
        userID: String?,
        client: JellyfinClient
    ) async throws -> MediaSourceInfo? {
        let info = try await client.send(Paths.getPostedPlaybackInfo(
            itemID: itemID,
            parameters: .init(
                userID: userID,
                maxStreamingBitrate: PlaybackSession.maxStreamingBitrate,
                mediaSourceID: mediaSourceID,
                enableDirectPlay: true,
                enableDirectStream: true,
                enableTranscoding: true,
                allowVideoStreamCopy: true,
                allowAudioStreamCopy: true
            ),
            PlaybackInfoDto(
                allowAudioStreamCopy: true,
                allowVideoStreamCopy: true,
                deviceProfile: PlaybackSession.deviceProfile,
                enableDirectPlay: true,
                enableDirectStream: true,
                enableTranscoding: true,
                maxStreamingBitrate: PlaybackSession.maxStreamingBitrate,
                mediaSourceID: mediaSourceID,
                userID: userID
            )
        )).value
        return info.mediaSources?.first { $0.id == mediaSourceID } ?? info.mediaSources?.first
    }
}
