//
//  DetailSummaryHeader.swift
//  Pelagica
//

import CoreGraphics
import JellyfinAPI
import SwiftUI

struct DetailSummaryHeader: View {
    let media: BaseItemDto
    let title: String
    let logo: CGImage?
    let secondaryLabel: String?
    let facts: DetailMediaFacts

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            TitleLogoView(title: title, logo: logo, maxSize: LayoutMetrics.heroLogoMaxSize)
            if let secondaryLabel, media.type != .movie, media.type != .series {
                Text(secondaryLabel)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            }
            MediaFactsLine(facts: facts)
        }
    }
}
