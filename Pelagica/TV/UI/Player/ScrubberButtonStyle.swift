//
//  ScrubberButtonStyle.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ScrubberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
    }
}
