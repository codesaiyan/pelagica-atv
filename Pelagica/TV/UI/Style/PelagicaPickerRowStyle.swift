//
//  PelagicaPickerRowStyle.swift
//  Pelagica
//

import SwiftUI

struct PelagicaPickerRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PelagicaPickerRowBody(configuration: configuration)
    }

    private struct PelagicaPickerRowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        private let cornerRadius: CGFloat = 16

        var body: some View {
            configuration.label
                .font(.heading)
                .foregroundStyle(.white)
                .padding(.horizontal, LayoutSpacing.section)
                .frame(height: 76)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Color.white.opacity(isFocused ? 0.08 : 0))
                )
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.99 : (isFocused ? 1.02 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}
