//
//  HomeHeroSummary.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeHeroSummary: View {
    let item: BaseItemDto

    private var taglines: [String] {
        (item.taglines ?? []).filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            // The tagline slot always exists. When empty, it still takes one line.
            Text(taglines.isEmpty ? " " : taglines.joined(separator: "\n"))
                .font(.bodyText)
                .foregroundStyle(.textSecondary)
                .lineLimit(1, reservesSpace: true)
                .accessibilityHidden(taglines.isEmpty)
            // Reserve a second blank line below it so every hero keeps the same
            // three-line gap from the detail line to the row title.
            Text(" ")
                .font(.bodyText)
                .lineLimit(1, reservesSpace: true)
                .accessibilityHidden(true)
        }
    }
}
