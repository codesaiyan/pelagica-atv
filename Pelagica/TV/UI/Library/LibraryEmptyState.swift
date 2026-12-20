//
//  LibraryEmptyState.swift
//  Pelagica
//

import SwiftUI

struct LibraryEmptyState: View {
    let emptyMessage: String
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "film.stack")
                .font(.iconLarge)
                .foregroundStyle(.white.opacity(0.3))

            Text(Strings.Library.noItemsTitle)
                .font(.heading)
                .foregroundStyle(.white)

            Text(emptyMessage)
                .font(.bodySmall)
                .foregroundStyle(.secondary)

            Button {
                onBack()
            } label: {
                Text(Strings.Common.back)
                    .font(.labelSmall)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.card)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}
