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
        VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
            Text(primaryLabel)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
            Text(secondaryLabel ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLineIsSecondary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
            Text(tertiaryLabel ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLineIsTertiary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
        }
    }

    private var primaryLabel: String {
        item.detailPrimaryLabel
    }

    private var secondaryLabel: String? {
        if item.type == .episode {
            return item.name
        }
        return remainingTimeText ?? item.productionYear.map(String.init)
    }

    private var tertiaryLabel: String? {
        guard item.type == .episode else { return nil }
        let parts = [item.detailEpisodeLabel, remainingTimeText].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var remainingTimeText: String? {
        let position = item.userData?.playbackPositionTicks ?? 0
        return RemainingTimeFormatter.text(
            duration: item.detailRunTimeSeconds,
            viewOffset: position > 0 ? Double(position) / 10_000_000 : nil
        )
    }

    private var remainingLineIsSecondary: Bool {
        remainingTimeText != nil && item.type != .episode
    }

    private var remainingLineIsTertiary: Bool {
        remainingTimeText != nil && item.type == .episode
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }
}
