//
//  DetailRelatedHubsSection.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailRelatedHubsSection: View {
    let items: IdentifiedArrayOf<BaseItemDto>
    let isLoading: Bool
    let errorMessage: String?
    let client: JellyfinClient?
    let entryTarget: ItemDetailBody.EntryTarget?
    let entryRequest: Int
    let onSelectItem: (BaseItemDto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            Divider()

            DetailRelatedHubsContent(
                items: items,
                isLoading: isLoading,
                errorMessage: errorMessage,
                client: client,
                entryTarget: entryTarget,
                entryRequest: entryRequest,
                onSelectItem: onSelectItem
            )
        }
        .padding(.horizontal, LayoutMetrics.detailSectionMargin)
        .padding(.bottom, LayoutSpacing.large)
    }
}
