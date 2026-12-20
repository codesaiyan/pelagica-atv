//
//  SeasonPillButton.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import NukeUI
import SwiftUI

struct SeasonPillButton: View {
    let title: String
    var progress: EpisodeProgress?
    let isSelected: Bool
    let onSelect: () -> Void
    var onFocus: () -> Void = {}
    var onBlur: () -> Void = {}

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: LayoutSpacing.close) {
                if let progress {
                    SeasonProgressIndicator(progress: progress)
                }
                Text(title)
            }
            .chipAppearance(isSelected: isSelected, isFocused: isFocused)
        }
        .buttonStyle(PlainActionButtonStyle())
        .focused($isFocused)
        .focusEffectDisabled()
        .onChange(of: isFocused) { _, focused in
            if focused {
                onFocus()
            } else {
                onBlur()
            }
        }
        .onPlayPauseCommand(perform: onSelect)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .seasonProgressAccessibility(progress)
    }
}
