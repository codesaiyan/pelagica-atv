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
            if model.isUpdatingFavorite(itemID: model.item.id) {
                ProgressView()
                    .controlSize(.small)
            } else {
                Label(model.favoriteActionTitle, systemImage: model.favoriteActionIcon)
                    .labelStyle(.iconOnly)
            }
        }
        .buttonStyle(HeroPillButtonStyle())
        .focusEffectDisabled()
        .disabled(model.isLoading || model.isUpdatingFavorite(itemID: model.item.id))
        .accessibilityLabel(Text(model.favoriteActionTitle))
    }
}
