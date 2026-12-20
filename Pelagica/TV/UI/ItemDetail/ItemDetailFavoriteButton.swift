//
//  ItemDetailFavoriteButton.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailFavoriteButton: View {
    let model: ItemDetailModel

    var body: some View {
        Button {
            model.toggleFavorite()
        } label: {
            HStack(spacing: LayoutSpacing.snug) {
                DetailRoundIcon(
                    systemImage: model.favoriteActionIcon,
                    isLoading: model.isUpdatingFavorite(itemID: model.item.id)
                )
                Text(model.favoriteActionTitle)
            }
        }
        .detailActionButtonStyle()
        .disabled(model.isLoading || model.isUpdatingFavorite(itemID: model.item.id))
    }
}
