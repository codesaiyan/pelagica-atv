//
//  HeroSummaryButtonStyle.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct HeroSummaryButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let inset: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(inset)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.surfaceRaised)
                    .opacity(isFocused ? 1 : 0)
            }
            .padding(-inset)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: isFocused)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
