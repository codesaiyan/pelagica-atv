//
//  PosterCardLabels.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct PosterCardLabels: View {
    let item: BaseItemDto
    let isFocused: Bool
    let height: CGFloat
    let reduceMotion: Bool

    /// Card labels: title, episode or time left, then episode number with the
    /// time left.
    var body: some View {
        let remainingTime = item.detailRemainingTimeText
        let remainingLine: CaptionLine? = remainingTime == nil
            ? nil
            : (item.type == .episode ? .tertiary : .secondary)
        let secondary = secondaryLabel(remainingTime: remainingLine == .secondary ? remainingTime : nil)
        let tertiary = tertiaryLabel(remainingTime: remainingLine == .tertiary ? remainingTime : nil)
        return VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
            Text(item.detailPrimaryLabel)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
            Text(secondary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLine == .secondary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
            Text(tertiary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLine == .tertiary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
        }
        // Follows the bottom edge of the focused artwork so the lifted card does not cover its caption.
        .offset(y: isFocused && !reduceMotion ? height * 0.025 : 0)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private enum CaptionLine {
        case secondary
        case tertiary
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }

    private func secondaryLabel(remainingTime: String?) -> String? {
        let year = item.productionYear.map(String.init)
        switch item.type {
        case .episode:
            return item.name
        case .season:
            return item.name ?? year
        case .series, .movie:
            return remainingTime ?? year
        default:
            if item.detailIsClip { return remainingTime }
            return remainingTime ?? year
        }
    }

    private func tertiaryLabel(remainingTime: String?) -> String? {
        guard item.type == .episode else { return nil }
        let parts = [item.detailEpisodeLabel, remainingTime].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
