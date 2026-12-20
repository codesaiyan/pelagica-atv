//
//  ExpandableHeroSummary.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

/// A summary that becomes focusable once it no longer fits its lines, with a
/// "More" hint opening it in full.
struct ExpandableHeroSummary: View {
    let summary: String
    let lineLimit: Int
    let onExpand: () -> Void

    @State private var visibleHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        Button(action: onExpand) {
            HStack(alignment: .lastTextBaseline, spacing: LayoutSpacing.regular) {
                Text(summary)
                    .font(.bodyText)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(lineLimit, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
                    .background(alignment: .topLeading) {
                        Text(summary)
                            .font(.bodyText)
                            .fixedSize(horizontal: false, vertical: true)
                            .hidden()
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { fullHeight = $0 }
                    }

                Text(DetailStrings.summaryMore)
                    .eyebrowStyle()
                    .foregroundStyle(.textPrimary)
                    .opacity(isTruncated ? 1 : 0)
            }
        }
        .buttonStyle(HeroSummaryButtonStyle())
        .disabled(!isTruncated)
    }

    private var isTruncated: Bool {
        fullHeight > visibleHeight + 1
    }
}
