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
            if model.isUpdatingWatchStatus {
                ProgressView()
                    .controlSize(.small)
            } else {
                Label(
                    model.shouldShowBothWatchActions ? DetailStrings.markWatched : model.watchActionTitle,
                    systemImage: model.watchActionIcon
                )
                .labelStyle(.iconOnly)
            }
        }
        .buttonStyle(HeroPillButtonStyle())
        .focusEffectDisabled()
        .disabled(model.isLoading || model.isUpdatingWatchStatus)
        .accessibilityLabel(
            Text(model.shouldShowBothWatchActions ? DetailStrings.markWatched : model.watchActionTitle)
        )
    }
}
