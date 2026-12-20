//
//  PlainActionButtonStyle.swift
//  Pelagica
//

import SwiftUI

/// A button that draws only its label. tvOS adds a white plate around a focused
/// `.plain` button; this style and `.focusEffectDisabled()` remove it.
struct PlainActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}
