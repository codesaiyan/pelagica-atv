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
            Label(DetailStrings.playFromStart, systemImage: "arrow.counterclockwise")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(HeroPillButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(Text(DetailStrings.playFromStart))
    }
}
