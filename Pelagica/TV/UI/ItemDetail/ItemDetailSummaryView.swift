//
//  ItemDetailSummaryView.swift
//  Pelagica
//
//  The whole summary of a title, opened from the cut-off one in the hero.
//

import CoreGraphics
import JellyfinAPI
import SwiftUI

struct DetailSummaryView: View {
    let media: BaseItemDto
    let title: String
    let secondaryLabel: String?
    let facts: DetailMediaFacts
    let client: JellyfinClient?
    let seriesItem: BaseItemDto?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayed: DisplayedSummary?

    private struct DisplayedSummary {
        let backdrop: CGImage?
        let logo: CGImage?
        let colors: [Color]
    }

    var body: some View {
        ZStack {
            if let displayed {
                MediaHeroBackgroundView(backdrop: displayed.backdrop, colors: displayed.colors)
                    .transition(.opacity)
            } else {
                HomeBackdropView(backdrop: nil, isLoading: true)
                    .ignoresSafeArea()
            }
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                DetailSummaryHeader(
                    media: media,
                    title: title,
                    logo: displayed?.logo,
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
        .task(id: urls.key) {
            await loadArtwork()
        }
    }

    private var urls: HeroArtwork.URLs {
        HeroArtwork.urls(for: media, seriesItem: seriesItem, client: client, size: .detail)
    }

    private func loadArtwork() async {
        let pair = await HeroArtwork.load(urls)
        guard !Task.isCancelled else { return }
        let colors: [Color]
        if let backdrop = pair.backdrop {
            colors = await ArtworkCorners.colors(of: backdrop)
        } else {
            colors = []
        }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            displayed = DisplayedSummary(
                backdrop: pair.backdrop,
                logo: pair.logo,
                colors: colors
            )
        }
    }
}
