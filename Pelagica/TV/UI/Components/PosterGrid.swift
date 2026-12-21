//
//  PosterGrid.swift
//  Pelagica
//
//  SwiftUI poster grid using the same PosterCard as Home.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct PosterGrid: View {
    let items: IdentifiedArrayOf<BaseItemDto>
    var isLoadingMore: Bool = false
    var prefetchThreshold: Int = 0
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onSelect: (BaseItemDto) -> Void
    var onDisplay: (BaseItemDto, Int) -> Void = { _, _ in }
    var focusesFirstCard: Bool = false

    @FocusState private var focusedItemID: String?

    var body: some View {
        LazyVGrid(
            columns: [
                GridItem(
                    .adaptive(
                        minimum: PelagicaTheme.posterWidth,
                        maximum: PelagicaTheme.posterWidth
                    ),
                    spacing: PelagicaTheme.cardSpacing,
                    alignment: .top
                )
            ],
            alignment: .leading,
            spacing: LayoutSpacing.page
        ) {
            ForEach(items) { item in
                let index = items.index(id: item.id) ?? 0
                PosterCard(
                    item: item,
                    client: client,
                    displayScale: displayScale,
                    onFocus: { _ in },
                    onSelect: onSelect,
                    itemFocus: $focusedItemID,
                    itemFocusID: item.id
                )
                .onAppear {
                    onDisplay(item, index)
                }
            }
            if isLoadingMore {
                // Keep skeleton IDs distinct from item IDs.
                ForEach((0..<max(prefetchThreshold, 1)).map { "skeleton-\($0)" }, id: \.self) { _ in
                    PosterSkeletonCard()
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .padding(.top, LayoutSpacing.medium)
        .onChange(of: items.first?.id, initial: true) { _, firstID in
            guard focusesFirstCard, firstID != nil else { return }
            guard focusedItemID == nil else { return }
            Task { @MainActor in
                await Task.yield()
                guard focusedItemID == nil, let currentID = items.first?.id else { return }
                focusedItemID = currentID
            }
        }
    }
}
