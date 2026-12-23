//
//  ChipAppearance.swift
//  Pelagica
//

import SwiftUI

struct ChipAppearance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let isFocused: Bool

    private var isHighlighted: Bool { isSelected || isFocused }

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, isHighlighted ? .light : .dark)
            .font(.facts.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, LayoutSpacing.section)
            .padding(.vertical, LayoutSpacing.close)
            .foregroundStyle(isHighlighted ? Color.black : Color.white)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.5))
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                    Capsule(style: .continuous)
                        .fill(Color.white)
                        .opacity(isHighlighted ? 1 : 0)
                }
            }
            .clipShape(Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(isFocused && !reduceMotion ? PelagicaTheme.heroPillFocusScale : 1)
            .shadow(
                color: .black.opacity(isFocused ? (DeviceCapabilities.usesSolidEffects ? 0.20 : 0.30) : 0),
                radius: isFocused ? (DeviceCapabilities.usesSolidEffects ? 4 : 14) : 0,
                y: isFocused ? (DeviceCapabilities.usesSolidEffects ? 2 : 8) : 0
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isFocused)
            .animation(Motion.crossfade, value: isSelected)
    }
}
