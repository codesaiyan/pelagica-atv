//
//  SearchEmptyState.swift
//  Pelagica
//

import SwiftUI

/// Shown while the search box is empty or when a typed search finds nothing.
struct SearchEmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: LayoutSpacing.section) {
            Image(systemName: icon)
                .font(.iconLarge)
                .foregroundStyle(.white.opacity(0.3))

            Text(title)
                .font(.heading)
                .foregroundStyle(.white)

            Text(message)
                .font(.bodySmall)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, LayoutSpacing.topInset)
    }
}
