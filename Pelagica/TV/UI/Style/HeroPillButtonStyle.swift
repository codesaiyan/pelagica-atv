//
//  HeroPillButtonStyle.swift
//  Pelagica
//

import SwiftUI

/// Capsule button used by the home hero carousel: dark resting fill, white fill and lift on focus.
struct HeroPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HeroPillButtonBody(configuration: configuration)
    }

    private struct HeroPillButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .environment(\.colorScheme, isFocused ? .light : .dark)
                .font(.body)
                .foregroundStyle(isFocused ? Color.black : Color.white)
                .tint(isFocused ? Color.black : Color.white)
                .lineLimit(1)
                .padding(.horizontal, PelagicaTheme.heroPillHorizontalPadding)
                .frame(minWidth: PelagicaTheme.heroPillHeight)
                .frame(height: PelagicaTheme.heroPillHeight)
                .background {
                    ZStack {
                        Capsule()
                            .fill(Color.black.opacity(0.5))
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                        Capsule()
                            .fill(Color.white)
                            .opacity(isFocused ? 1 : 0)
                    }
                }
                .clipShape(Capsule())
                .scaleEffect(isFocused ? PelagicaTheme.heroPillFocusScale : 1)
                .shadow(
                    color: .black.opacity(isFocused ? (DeviceCapabilities.usesSolidEffects ? 0.20 : 0.30) : 0),
                    radius: isFocused ? (DeviceCapabilities.usesSolidEffects ? 4 : 14) : 0,
                    y: isFocused ? (DeviceCapabilities.usesSolidEffects ? 2 : 8) : 0
                )
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
                .animation(.easeOut(duration: 0.16), value: isFocused)
                .contentShape(Capsule())
        }
    }
}
