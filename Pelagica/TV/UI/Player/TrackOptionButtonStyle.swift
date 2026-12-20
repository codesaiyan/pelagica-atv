//
//  TrackOptionButtonStyle.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct TrackOptionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TrackOptionBody(configuration: configuration)
    }

    private struct TrackOptionBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.cardTitle)
                .foregroundStyle(isFocused ? .black : .white)
                .padding(.horizontal, LayoutSpacing.roomy)
                .padding(.vertical, LayoutSpacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(isFocused ? Color.white : Color.clear)
                )
                .animation(.easeOut(duration: 0.12), value: isFocused)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
