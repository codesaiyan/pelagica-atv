//
//  LibraryEmptyState.swift
//  Pelagica
//

import SwiftUI

struct LibraryEmptyState: View {
    let emptyMessage: String
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: LayoutSpacing.section) {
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
                    .padding(.horizontal, LayoutSpacing.section)
                    .padding(.vertical, LayoutSpacing.medium)
            }
            .buttonStyle(.card)
            .padding(.top, LayoutSpacing.medium)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, LayoutSpacing.topInset)
    }
}
