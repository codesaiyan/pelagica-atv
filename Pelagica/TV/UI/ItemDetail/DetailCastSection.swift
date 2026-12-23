//
//  DetailCastSection.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailCastSection: View {
    let cast: [DetailCastMember]
    let isLoading: Bool
    let entryTarget: ItemDetailBody.EntryTarget?
    let entryRequest: Int
    let onSelectPerson: (DetailCastMember) -> Void

    var body: some View {
        if isLoading || !cast.isEmpty {
            VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
                Divider()

                MediaHubSection(title: DetailStrings.castTitle) {
                    if cast.isEmpty {
                        CastSkeleton()
                    } else {
                        CastCarousel(
                            cast: cast,
                            entryTarget: entryTarget,
                            entryRequest: entryRequest,
                            onSelectPerson: onSelectPerson
                        )
                    }
                }
            }
            .padding(.horizontal, LayoutMetrics.detailSectionMargin)
            .padding(.bottom, LayoutSpacing.large)
        }
    }
}
