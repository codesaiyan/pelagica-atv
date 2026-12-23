//
//  PelagicaStyle.swift
//  Pelagica
//

import SwiftUI

extension View {
    func cardFocusRingHalo() -> some View {
        shadow(
            color: PelagicaTheme.cardFocusRingColor.opacity(PelagicaTheme.cardFocusRingCoreGlowOpacity),
            radius: PelagicaTheme.cardFocusRingCoreGlowRadius
        )
        .shadow(
            color: PelagicaTheme.cardFocusRingColor.opacity(PelagicaTheme.cardFocusRingMidGlowOpacity),
            radius: PelagicaTheme.cardFocusRingMidGlowRadius
        )
        .shadow(
            color: PelagicaTheme.cardFocusRingColor.opacity(PelagicaTheme.cardFocusRingHaloOpacity),
            radius: PelagicaTheme.cardFocusRingHaloRadius
        )
    }

    func pelagicaFocusRing(isFocused: Bool, cornerRadius: CGFloat, offset: CGFloat = 7) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius + offset)
                .stroke(Color.white.opacity(0.6), lineWidth: 4.5)
                .padding(-offset)
                .opacity(isFocused ? 1 : 0)
        )
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}

struct PelagicaToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: LayoutSpacing.section) {
                configuration.label
                    .font(.heading)
                    .foregroundStyle(.white)

                Spacer()

                PelagicaSwitch(isOn: configuration.isOn)
            }
        }
        .buttonStyle(PelagicaToggleButtonStyle())
    }

    private struct PelagicaToggleButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            PelagicaToggleButtonBody(configuration: configuration)
        }
    }

    private struct PelagicaToggleButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        private let cornerRadius: CGFloat = 16

        var body: some View {
            configuration.label
                .padding(.horizontal, LayoutSpacing.roomy)
                .padding(.vertical, LayoutSpacing.regular)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Color.white.opacity(isFocused ? 0.08 : 0))
                )
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.99 : 1)
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }

    private struct PelagicaSwitch: View {
        let isOn: Bool
        @Environment(\.isEnabled) private var isEnabled

        private let width: CGFloat = 88
        private let height: CGFloat = 48
        private let knobInset: CGFloat = 5

        var body: some View {
            Capsule()
                .fill(isOn ? Color(white: 0.9) : .white.opacity(0.08))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(isOn ? 0 : 0.35), lineWidth: 1.5)
                )
                .overlay(alignment: isOn ? .trailing : .leading) {
                    AnyShape(.circle)
                        .fill(isOn ? Color.black : Color.white.opacity(0.7))
                        .padding(knobInset)
                }
                .frame(width: width, height: height)
                .opacity(isEnabled ? 1 : 0.3)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isOn)
        }
    }
}
