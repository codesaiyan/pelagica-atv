//
//  ItemDetailPlayButton.swift
//  Pelagica
//

import SwiftUI

struct ItemDetailPlayButton: View {
    let model: ItemDetailModel
    var isPlayButtonFocused: FocusState<Bool>.Binding

    var body: some View {
        Button {
            model.play()
        } label: {
            HStack(spacing: LayoutSpacing.medium) {
                PlayProgressIcon(progress: model.playProgress)
                Text(model.playLabel)
                    .lineLimit(1)
                    .layoutPriority(1)
                if let remainingTime = model.playSubtitle {
                    Text(verbatim: "· \(remainingTime)")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .font(.facts.weight(.semibold))
            .padding(.horizontal, LayoutSpacing.medium)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        // Kept enabled while a series resolves its next episode, so the initial focus can land on it.
        .focused(isPlayButtonFocused)
    }
}
