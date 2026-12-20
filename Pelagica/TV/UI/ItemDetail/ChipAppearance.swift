//
//  ChipAppearance.swift
//  Pelagica
//

import SwiftUI

struct ChipAppearance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(.facts.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, LayoutSpacing.section)
            .padding(.vertical, LayoutSpacing.close)
            .foregroundStyle(isSelected ? Color.black : .textPrimary)
            .background(background, in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(isFocused && !reduceMotion ? CardFocusStyle.focusedScale : 1)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: isFocused)
            .animation(Motion.crossfade, value: isSelected)
    }

    private var background: Color {
        if isSelected { return .white }
        return isFocused ? .white.opacity(0.3) : .surfaceRaised
    }
}
