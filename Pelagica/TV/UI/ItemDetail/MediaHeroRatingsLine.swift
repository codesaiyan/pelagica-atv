//
//  MediaHeroRatingsLine.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct MediaHeroRatingsLine: View {
    let media: BaseItemDto

    @ViewBuilder
    var body: some View {
        if media.communityRating != nil || media.criticRating != nil {
            HStack(spacing: LayoutSpacing.regular) {
                if let community = media.communityRating {
                    DetailRatingLabel(kind: .community(Double(community)))
                }
                if let critics = media.criticRating {
                    DetailRatingLabel(kind: .critics(Double(critics)))
                }
            }
            .font(.facts)
            .foregroundStyle(.textSecondary)
        }
    }
}
