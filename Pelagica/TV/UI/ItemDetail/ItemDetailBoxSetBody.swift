//
//  ItemDetailBoxSetBody.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// A box set is a list of titles: no play button, no sort, 6 cards per row.
struct ItemDetailBoxSetBody: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let model: ItemDetailModel

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                Text(model.item.name ?? Strings.Common.noTitle)
                    .font(.screenTitle)
                    .foregroundStyle(.white)
                    .padding(.top, LayoutSpacing.page)
                    .padding(.bottom, LayoutSpacing.large)

                ScrollView {
                    PosterGrid(
                        items: model.boxSetItems,
                        isLoadingMore: model.isLoadingMoreBoxSetItems,
                        prefetchThreshold: 6,
                        client: appState.client,
                        displayScale: displayScale,
                        onSelect: { navigationCoordinator.openItem($0) },
                        onDisplay: { _, index in model.loadMoreBoxSetItemsIfNeeded(at: index) },
                        focusesFirstCard: true
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, LayoutSpacing.page)
                }
            }
        }
    }
}
