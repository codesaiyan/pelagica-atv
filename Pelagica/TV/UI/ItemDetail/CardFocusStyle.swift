//
//  CardFocusStyle.swift
//  Pelagica
//

import SwiftUI

struct CardFocusStyle: ViewModifier {
    static let focusedScale = PelagicaTheme.cardFocusScale

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isFocused: Bool
    var isPressed = false

    func body(content: Content) -> some View {
        content
            .shadow(
                color: .black.opacity(isFocused ? 0.45 : 0),
                radius: isFocused ? 18 : 0,
                y: isFocused ? 8 : 0
            )
            .animation(Motion.focus, value: isFocused)
            .scaleEffect(scale)
            .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: scale)
    }

    private var scale: CGFloat {
        guard !reduceMotion else { return 1 }
        if isPressed { return 0.97 }
        return isFocused ? Self.focusedScale : 1
    }
}
