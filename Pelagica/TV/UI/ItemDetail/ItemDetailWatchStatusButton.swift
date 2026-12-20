//
//  ItemDetailWatchStatusButton.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailWatchStatusButton: View {
    let model: ItemDetailModel

    var body: some View {
        Button {
            if model.shouldShowBothWatchActions {
                Task { await model.setPlayed(model.item, played: true) }
            } else {
                model.toggleWatchStatus()
            }
        } label: {
            HStack(spacing: LayoutSpacing.snug) {
                DetailRoundIcon(systemImage: model.watchActionIcon, isLoading: model.isUpdatingWatchStatus)
                Text(model.shouldShowBothWatchActions ? DetailStrings.markWatched : model.watchActionTitle)
            }
        }
        .detailActionButtonStyle()
        .disabled(model.isLoading || model.isUpdatingWatchStatus)
    }
}
