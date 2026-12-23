//
//  ItemDetailActionButtonsRow.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailActionButtonsRow: View {
    let model: ItemDetailModel
    let media: BaseItemDto
    var isPlayButtonFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: LayoutSpacing.regular) {
            ItemDetailPlayButton(model: model, isPlayButtonFocused: isPlayButtonFocused)

            DetailTrackPickers(model: model, media: media)

            if model.showsPlayFromStartButton {
                ItemDetailPlayFromStartButton(model: model)
            }

            ItemDetailWatchStatusButton(model: model)

            if model.shouldShowFavoriteButton {
                ItemDetailFavoriteButton(model: model)
            }
        }
        // Full width so moving up from the right side of a rail below still lands on an action.
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
}
