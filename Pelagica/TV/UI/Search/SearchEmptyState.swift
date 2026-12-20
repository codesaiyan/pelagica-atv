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
        VStack(spacing: 24) {
            Image(systemName: icon)
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.3))

            Text(title)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)

            Text(message)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}
