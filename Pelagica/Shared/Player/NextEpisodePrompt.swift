//
//  NextEpisodePrompt.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Text for the next-episode chip and floating prompt.
nonisolated struct NextEpisodePrompt: Equatable, Sendable {
    static let metadataSeparator = " · "

    let label: String
    /// `S1, E3 · Title` for an episode, the title for a movie reached through a queue.
    let metadata: String?

    static func make(for item: BaseItemDto) -> NextEpisodePrompt {
        NextEpisodePrompt(
            label: item.type == .episode ? Strings.Player.nextEpisode : Strings.Player.upNext,
            metadata: metadata(for: item)
        )
    }

    /// `S1, E3`, `S1`, `E3`, or an empty string, by whichever numbers the item carries.
    static func seasonEpisode(season: Int?, episode: Int?) -> String {
        var parts: [String] = []
        if let season { parts.append("S\(season)") }
        if let episode { parts.append("E\(episode)") }
        return parts.joined(separator: ", ")
    }

    static func metadata(for item: BaseItemDto) -> String? {
        let token = seasonEpisode(season: item.parentIndexNumber, episode: item.indexNumber)
        let name = item.name ?? ""
        if name.isEmpty { return token.isEmpty ? nil : token }
        return token.isEmpty ? name : token + metadataSeparator + name
    }
}
