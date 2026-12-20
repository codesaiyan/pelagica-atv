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
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.3))

            Text(Strings.Library.noItemsTitle)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)

            Text(emptyMessage)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)

            Button {
                onBack()
            } label: {
                Text(Strings.Common.back)
                    .font(.system(size: 20, weight: .medium))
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
