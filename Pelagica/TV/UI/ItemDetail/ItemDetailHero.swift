//
//  ItemDetailHero.swift
//  Pelagica
//
//  Hero text block for the tvOS detail page: title logo, facts, ratings
//  and the cut-off summary with its "More" button.
//

import CoreGraphics
import JellyfinAPI
import SwiftUI

// MARK: - Hero content transition

// MARK: - Hero content

struct MediaHeroDetailsView: View {
    let media: BaseItemDto
    let title: String
    let logo: CGImage?
    let facts: DetailMediaFacts
    let badges: [String]
    let summary: String?
    let onExpandSummary: (() -> Void)?
    let reservedLines: HeroLines
    private let summaryLineLimit = 3

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            TitleLogoView(
                title: title,
                logo: logo,
                maxSize: LayoutMetrics.heroLogoMaxSize
            )
            .frame(height: LayoutMetrics.heroLogoMaxSize.height, alignment: .bottomLeading)

            if let secondary = media.detailSecondaryLabel, media.type != .movie, media.type != .series {
                Text(secondary)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            } else if reservedLines.contains(.secondaryLabel) {
                lineSpacer(font: .facts.weight(.semibold))
            }

            ZStack(alignment: .leading) {
                if reservedLines.contains(.facts) {
                    // A badge is taller than the text, so it sets the room of a line.
                    TechBadge(text: "4K").hidden()
                }
                HStack(spacing: LayoutSpacing.section) {
                    MediaFactsLine(facts: facts, badges: badges)
                    MediaHeroRatingsLine(media: media)
                }
            }

            MediaHeroSummaryView(
                summary: summary,
                onExpandSummary: onExpandSummary,
                reservedLines: reservedLines,
                summaryLineLimit: summaryLineLimit
            )
        }
    }

    private func lineSpacer(font: Font) -> some View {
        Text(verbatim: " ")
            .font(font)
            .hidden()
    }
}

// MARK: - Facts, badges and ratings
