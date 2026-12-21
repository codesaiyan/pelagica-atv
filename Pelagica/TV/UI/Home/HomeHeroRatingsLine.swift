//
//  HomeHeroRatingsLine.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeHeroRatingsLine: View {
    let detailsItem: BaseItemDto

    @ViewBuilder
    var body: some View {
        if DetailRatingPolicy.hasRatings(
            community: detailsItem.communityRating.map { Double($0) },
            critics: detailsItem.criticRating.map { Double($0) }
        ) {
            HStack(spacing: LayoutSpacing.regular) {
                if let community = detailsItem.communityRating {
                    DetailRatingLabel(kind: .community(Double(community)))
                }
                if let critics = detailsItem.criticRating {
                    DetailRatingLabel(kind: .critics(Double(critics)))
                }
            }
            .font(.facts)
            .foregroundStyle(.textSecondary)
        }
    }
}
