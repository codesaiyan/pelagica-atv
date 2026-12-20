//
//  PelagicaButtonStyle.swift
//  Pelagica
//

import SwiftUI

struct PelagicaButtonStyle: ButtonStyle {
    var emphasis: PelagicaButtonEmphasis = .primary

    func makeBody(configuration: Configuration) -> some View {
        PelagicaButtonBody(configuration: configuration, emphasis: emphasis)
    }

    private struct PelagicaButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let emphasis: PelagicaButtonEmphasis
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        private let cornerRadius: CGFloat = 16

        var body: some View {
            configuration.label
                .font(.heading)
                .lineLimit(1)
                .foregroundStyle(foreground)
                .padding(.horizontal, LayoutSpacing.xLarge)
                .frame(maxWidth: .infinity)
                .frame(height: emphasis == .plain ? nil : 76)
                .padding(.vertical, emphasis == .plain ? LayoutSpacing.regular : LayoutSpacing.none)
                .background {
                    if emphasis != .plain {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(fill)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius)
                                    .strokeBorder(
                                        Color.white.opacity(emphasis == .secondary ? 0.35 : 0),
                                        lineWidth: 1.5
                                    )
                            )
                    }
                }
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.03 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }

        private var foreground: Color {
            guard isEnabled else { return .white.opacity(0.3) }
            switch emphasis {
            case .primary: return .black
            case .secondary, .plain: return .white
            }
        }

        private var fill: Color {
            guard isEnabled else { return .white.opacity(0.05) }
            switch emphasis {
            case .primary: return Color(white: 0.9)
            case .secondary: return .white.opacity(0.08)
            case .plain: return .clear
            }
        }
    }
}
