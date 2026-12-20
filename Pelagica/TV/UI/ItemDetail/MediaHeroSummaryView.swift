//
//  MediaHeroSummaryView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct MediaHeroSummaryView: View {
    let media: BaseItemDto
    let onExpandSummary: ((BaseItemDto) -> Void)?
    let reservedLines: HeroLines
    let summaryLineLimit: Int

    var body: some View {
        HeightFittingLines(lineLimit: summaryLineLimit, isEnabled: false) { summary(lineLimit: $0) }
    }

    @ViewBuilder
    private func summary(lineLimit summaryLineLimit: Int) -> some View {
        if let summary = media.overview, !summary.isEmpty {
            if let onExpandSummary {
                ExpandableHeroSummary(summary: summary, lineLimit: summaryLineLimit) {
                    onExpandSummary(media)
                }
            } else {
                Text(summary)
                    .font(.bodyText)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(summaryLineLimit, reservesSpace: true)
            }
        } else if reservedLines.contains(.summary) {
            Text(verbatim: " ")
                .font(.bodyText)
                .lineLimit(summaryLineLimit, reservesSpace: true)
                .hidden()
        }
    }
}
