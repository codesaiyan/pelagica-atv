//
//  PlayerTitleLines.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Header and second line for the player title and Now Playing metadata.
nonisolated struct PlayerTitleLines: Equatable, Sendable {
    let header: String
    let subtitle: String?

    static func make(for item: BaseItemDto) -> PlayerTitleLines {
        if item.type == .episode {
            let season = item.parentIndexNumber ?? 1
            let episode = item.indexNumber ?? 1
            return PlayerTitleLines(
                header: item.seriesName ?? item.name ?? "",
                subtitle: "S\(season):E\(episode) \(item.name ?? "")"
            )
        }
        return PlayerTitleLines(
            header: item.name ?? "",
            subtitle: item.productionYear.map(String.init)
        )
    }
}
