//
//  TrackOptionButtonStyle.swift
//  Pelagica
//

import SwiftUI

/// Dropdown row in the Sodalite player menu: a steady-height row that lights up when focused.
struct TrackOptionButtonStyle: ButtonStyle {
    static let rowHeight: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        TrackOptionBody(configuration: configuration)
    }

    private struct TrackOptionBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.playerChipLabel)
                .foregroundStyle(isFocused ? .white : .white.opacity(0.8))
                .padding(.horizontal, LayoutSpacing.regular)
                .frame(height: TrackOptionButtonStyle.rowHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(isFocused ? 0.25 : 0))
                .animation(.smooth(duration: 0.32), value: isFocused)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
