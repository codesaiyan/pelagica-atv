//
//  PelagicaCircleButtonStyle.swift
//  Pelagica
//

import SwiftUI

struct PelagicaCircleButtonStyle: ButtonStyle {
    var diameter: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        PelagicaCircleButtonBody(configuration: configuration, diameter: diameter)
    }

    private struct PelagicaCircleButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let diameter: CGFloat
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .frame(width: diameter, height: diameter)
                .clipShape(.circle)
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: diameter / 2)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.03 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}
