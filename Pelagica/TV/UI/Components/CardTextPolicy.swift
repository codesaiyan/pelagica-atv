//
//  CardTextPolicy.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure label selection for poster and landscape cards.
nonisolated enum CardTextPolicy {
    nonisolated enum RemainingLine: Equatable {
        case secondary
        case tertiary
    }

    nonisolated struct Labels: Equatable {
        let primary: String
        let secondary: String?
        let tertiary: String?
        let remainingLine: RemainingLine?
    }

    static func posterLabels(for item: BaseItemDto) -> Labels {
        let remainingTime = item.detailRemainingTimeText
        let remainingLine: RemainingLine? = remainingTime == nil
            ? nil
            : (item.type == .episode ? .tertiary : .secondary)
        return Labels(
            primary: item.detailPrimaryLabel,
            secondary: posterSecondaryLabel(
                for: item,
                remainingTime: remainingLine == .secondary ? remainingTime : nil
            ),
            tertiary: tertiaryLabel(
                for: item,
                remainingTime: remainingLine == .tertiary ? remainingTime : nil
            ),
            remainingLine: remainingLine
        )
    }

    static func landscapeLabels(for item: BaseItemDto) -> Labels {
        let remainingTime = item.detailRemainingTimeText
        let remainingLine: RemainingLine? = remainingTime == nil
            ? nil
            : (item.type == .episode ? .tertiary : .secondary)
        return Labels(
            primary: item.detailPrimaryLabel,
            secondary: item.type == .episode
                ? item.name
                : (remainingTime ?? item.productionYear.map(String.init)),
            tertiary: tertiaryLabel(
                for: item,
                remainingTime: item.type == .episode ? remainingTime : nil
            ),
            remainingLine: remainingLine
        )
    }

    static func episodeLeadingBadge(isOnDeck: Bool, hasProgress: Bool) -> String? {
        guard isOnDeck else { return nil }
        return hasProgress ? DetailStrings.inProgress : DetailStrings.upNext
    }

    private static func posterSecondaryLabel(for item: BaseItemDto, remainingTime: String?) -> String? {
        let year = item.productionYear.map(String.init)
        switch item.type {
        case .episode:
            return item.name
        case .season:
            return item.name ?? year
        case .series, .movie:
            return remainingTime ?? year
        default:
            if item.detailIsClip { return remainingTime }
            return remainingTime ?? year
        }
    }

    private static func tertiaryLabel(for item: BaseItemDto, remainingTime: String?) -> String? {
        guard item.type == .episode else { return nil }
        let parts = [item.detailEpisodeLabel, remainingTime].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
