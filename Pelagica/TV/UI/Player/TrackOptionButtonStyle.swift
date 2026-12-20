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
                .padding(.vertical, LayoutSpacing.regular)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.white.opacity(isFocused ? 1 : 0))
                )
                .scaleEffect(isFocused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}
