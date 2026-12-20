//
//  MediaFactsLine.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct MediaFactsLine: View {
    let facts: DetailMediaFacts
    var badges: [String] = []

    var body: some View {
        if !facts.isEmpty || !badges.isEmpty {
            HStack(spacing: LayoutSpacing.regular) {
                if !facts.tokens.isEmpty {
                    Text(facts.tokens.joined(separator: " · "))
                        .font(.facts)
                        .foregroundStyle(.textSecondary)
                        .lineLimit(1)
                }
                if let contentRating = facts.contentRating {
                    ContentRatingBadge(text: contentRating)
                }
                ForEach(badges, id: \.self) { badge in
                    TechBadge(text: badge)
                }
            }
        }
    }
}
