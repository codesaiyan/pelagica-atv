//
//  ItemDetailPlayFromStartButton.swift
//  Pelagica
//

import SwiftUI

struct ItemDetailPlayFromStartButton: View {
    let model: ItemDetailModel

    var body: some View {
        Button {
            model.playFromStart()
        } label: {
            HStack(spacing: LayoutSpacing.snug) {
                DetailRoundIcon(systemImage: "arrow.counterclockwise")
                Text(DetailStrings.playFromStart)
            }
        }
        .detailActionButtonStyle()
    }
}
