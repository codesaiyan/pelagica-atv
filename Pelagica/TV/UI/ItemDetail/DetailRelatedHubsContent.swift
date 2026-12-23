//
//  DetailRelatedHubsContent.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailRelatedHubsContent: View {
    @Environment(\.displayScale) private var displayScale

    let items: IdentifiedArrayOf<BaseItemDto>
    let isLoading: Bool
    let errorMessage: String?
    let client: JellyfinClient?
    let entryTarget: ItemDetailBody.EntryTarget?
    let entryRequest: Int
    let onSelectItem: (BaseItemDto) -> Void

    @ViewBuilder
    var body: some View {
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.facts)
        } else if isLoading, items.isEmpty {
            HStack(spacing: LayoutSpacing.snug) {
                ProgressView()
                    .controlSize(.small)
                Text(DetailStrings.loadingRelated)
                    .font(.facts)
                    .foregroundStyle(.secondary)
            }
        } else if items.isEmpty {
            Text(DetailStrings.noRelated)
                .font(.facts)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: LayoutSpacing.roomy) {
                MediaHubSection(title: DetailStrings.similarTitle) {
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                            ForEach(items) { item in
                                PosterCard(
                                    item: item,
                                    client: client,
                                    displayScale: displayScale,
                                    onFocus: { _ in },
                                    onSelect: onSelectItem,
                                    focusRequest: entryTarget == .similar(item.id ?? "") ? entryRequest : 0
                                )
                            }
                        }
                        .padding(.vertical, LayoutSpacing.medium)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .focusSection()
                }
            }
        }
    }
}
