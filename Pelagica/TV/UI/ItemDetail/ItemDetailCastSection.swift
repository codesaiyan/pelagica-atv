//
//  ItemDetailCastSection.swift
//  Pelagica
//
//  Cast and related rails for the tvOS detail page.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

// MARK: - Cast

struct CastSkeleton: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(0 ..< 8, id: \.self) { _ in
                    VStack(spacing: LayoutMetrics.cardLabelSpacing) {
                        AnyShape(.circle)
                            .fill(.surfaceSubtle)
                            .frame(width: LayoutMetrics.castAvatarSize, height: LayoutMetrics.castAvatarSize)
                        VStack(spacing: LayoutSpacing.hairline) {
                            SkeletonLine(font: .cardTitle, fraction: 1)
                                .frame(width: LayoutMetrics.castCardWidth * 0.7)
                            SkeletonLine(font: .cardMetadata, fraction: 1)
                                .frame(width: LayoutMetrics.castCardWidth * 0.5)
                        }
                    }
                    .frame(width: LayoutMetrics.castCardWidth)
                }
            }
            .padding(.vertical, LayoutMetrics.railVerticalInset)
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(DetailStrings.loading))
    }
}

// MARK: - Related hubs

// MARK: - Hub section and carousel
