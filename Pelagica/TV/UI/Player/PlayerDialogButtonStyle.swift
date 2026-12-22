//
//  PlayerDialogButtonStyle.swift
//  Pelagica
//

import SwiftUI

/// Focused dialog button in the player: fills white, or red when destructive, and turns its text
/// black. Unfocused, it rests on a faint white fill. Matches the player chip focus look.
struct PlayerDialogButtonStyle: ButtonStyle {
    let destructive: Bool
    let horizontalPadding: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        PlayerDialogButtonBody(
            configuration: configuration,
            destructive: destructive,
            horizontalPadding: horizontalPadding
        )
    }

    private struct PlayerDialogButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let destructive: Bool
        let horizontalPadding: CGFloat

        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.playerPanelBodySemibold)
                .foregroundStyle(isFocused ? .black : (destructive ? .red : .white))
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, LayoutSpacing.regular)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(focusedFill)
                )
                .opacity(configuration.isPressed ? 0.85 : 1)
        }

        private var focusedFill: Color {
            if isFocused { return destructive ? .red : .white }
            return .white.opacity(0.12)
        }
    }
}
