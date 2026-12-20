//
//  ItemDetailSummaryView.swift
//  Pelagica
//
//  The whole summary of a title, opened from the cut-off one in the hero.
//

import JellyfinAPI
import SwiftUI

struct DetailSummaryView: View {
    let media: BaseItemDto
    let title: String
    let logoURL: URL?
    let secondaryLabel: String?
    let facts: DetailMediaFacts
    let client: JellyfinClient?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            MediaHeroBackgroundView(item: media, client: client)
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                DetailSummaryHeader(
                    media: media,
                    title: title,
                    logoURL: logoURL,
                    secondaryLabel: secondaryLabel,
                    facts: facts
                )
                // Short summaries sit centred with the header; only long ones get a scrolling area.
                ViewThatFits(in: .vertical) {
                    DetailSummaryText(media: media)
                    DetailSummaryScrollView(media: media)
                }
            }
            .frame(maxWidth: 1200, alignment: .leading)
            .padding(.vertical, LayoutSpacing.screenEdge)
        }
        .onExitCommand { dismiss() }
    }
}
