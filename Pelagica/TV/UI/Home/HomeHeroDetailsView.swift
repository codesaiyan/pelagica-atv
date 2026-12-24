//
//  HomeHeroDetailsView.swift
//  Pelagica
//

import CoreGraphics
import JellyfinAPI
import SwiftUI

struct HomeHeroDetailsView: View {
    let item: BaseItemDto
    let seriesItem: BaseItemDto?
    let logo: CGImage?

    private var detailsItem: BaseItemDto {
        item.type == .episode ? (seriesItem ?? item) : item
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            TitleLogoView(
                title: item.detailPrimaryLabel,
                logo: logo,
                maxSize: LayoutMetrics.heroLogoMaxSize
            )
            .frame(height: LayoutMetrics.heroLogoMaxSize.height, alignment: .bottomLeading)

            if let secondary = item.detailSecondaryLabel, item.type != .movie, item.type != .series {
                Text(secondary)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            }

            HStack(spacing: LayoutSpacing.section) {
                MediaFactsLine(facts: facts)
                HomeHeroRatingsLine(detailsItem: detailsItem)
            }

            HomeHeroSummary(item: detailsItem)
        }
    }

    private var facts: DetailMediaFacts {
        HomeHeroText.facts(for: item, detailsItem: detailsItem)
    }
}
