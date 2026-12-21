//
//  HomeHeroText.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure copy selection for the Home hero.
nonisolated enum HomeHeroText {
    static func taglines(for item: BaseItemDto) -> [String] {
        (item.taglines ?? []).filter { !$0.isEmpty }
    }

    static func summary(for item: BaseItemDto) -> String {
        let taglines = taglines(for: item)
        return taglines.isEmpty ? " " : taglines.joined(separator: "\n")
    }

    static func facts(for item: BaseItemDto, detailsItem: BaseItemDto) -> DetailMediaFacts {
        var result = DetailFactsFormatter.facts(for: detailsItem)
        if item.type == .episode, let episode = item.detailEpisodeLabel, !result.tokens.contains(episode) {
            result.tokens.insert(episode, at: 0)
        }
        return result
    }
}
