//
//  DetailPlaybackPolicy.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure playback and action decisions for the item detail page.
nonisolated enum DetailPlaybackPolicy {
    struct WatchActionState: Equatable {
        let isPlayed: Bool
        let hasProgress: Bool
        let showsBothActions: Bool
        let toggleSetsPlayed: Bool
        let icon: String
        let title: String
    }

    static func watchActionState(isPlayed: Bool, hasProgress: Bool) -> WatchActionState {
        WatchActionState(
            isPlayed: isPlayed,
            hasProgress: hasProgress,
            showsBothActions: hasProgress,
            toggleSetsPlayed: hasProgress ? true : !isPlayed,
            icon: isPlayed ? "checkmark.circle.fill" : "checkmark.circle",
            title: isPlayed ? DetailStrings.markUnwatched : DetailStrings.markWatched
        )
    }

    static func toggledPlayedTarget(currentlyPlayed: Bool) -> Bool {
        !currentlyPlayed
    }

    static func playTarget(
        item: BaseItemDto,
        nextEpisode: BaseItemDto?,
        episodes: some Collection<BaseItemDto>,
        boxSetItems: some Collection<BaseItemDto>
    ) -> BaseItemDto? {
        switch item.type {
        case .series:
            return nextEpisode ?? episodes.first
        case .season:
            return episodes.first(where: { !$0.detailIsPlayed }) ?? episodes.first ?? item
        case .boxSet:
            return nextBoxSetItem(from: boxSetItems)
        default:
            return item
        }
    }

    static func nextBoxSetItem(from items: some Collection<BaseItemDto>) -> BaseItemDto? {
        guard !items.isEmpty else { return nil }
        let playable = CollectionSorting.sort(Array(items), by: .premiereDateAsc)
            .filter { $0.isFolder != true }
        let inProgress = playable.first {
            ($0.userData?.playbackPositionTicks ?? 0) > 0 && $0.userData?.isPlayed != true
        }
        return inProgress
            ?? playable.first { $0.userData?.isPlayed != true }
            ?? playable.first
    }

    static func playActionTitle(for target: BaseItemDto?) -> String {
        guard let target else { return DetailStrings.play }
        return target.detailHasProgress ? DetailStrings.resume : DetailStrings.play
    }

    static func playLabel(for item: BaseItemDto, target: BaseItemDto?) -> String {
        let title = playActionTitle(for: target)
        guard [.series, .season].contains(item.type),
              let episode = target?.detailEpisodeLabel else {
            return title
        }
        return "\(title) \(episode)"
    }

    static func isFavorite(
        target: BaseItemDto,
        rootItem: BaseItemDto,
        rootIsFavorite: Bool,
        overrides: [String: Bool]
    ) -> Bool {
        guard let id = target.id else { return false }
        if id == rootItem.id { return rootIsFavorite }
        if let override = overrides[id] { return override }
        return target.userData?.isFavorite ?? false
    }
}
