//
//  HomeLandscapeCardLabels.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeLandscapeCardLabels: View {
    let item: BaseItemDto
    let isFocused: Bool

    /// Card labels: title, episode or time left, then episode number with the
    /// time left.
    var body: some View {
        let labels = CardTextPolicy.landscapeLabels(for: item)
        VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
            Text(labels.primary)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
            Text(labels.secondary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(labels.remainingLine == .secondary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
            Text(labels.tertiary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(labels.remainingLine == .tertiary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
        }
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }
}
