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

            VStack(alignment: .leading, spacing: 0) {
                Text(model.item.name ?? Strings.Common.noTitle)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 60)
                    .padding(.bottom, 32)

                ScrollView {
                    PosterGrid(
                        items: model.boxSetItems,
                        isLoadingMore: model.isLoadingMoreBoxSetItems,
                        prefetchThreshold: 6,
                        client: appState.client,
                        displayScale: displayScale,
                        onSelect: { navigationCoordinator.openItem($0) },
                        onDisplay: { _, index in model.loadMoreBoxSetItemsIfNeeded(at: index) }
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, 60)
                }
            }
        }
    }
}
