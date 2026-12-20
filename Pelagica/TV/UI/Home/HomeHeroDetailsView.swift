//
//  HomeHeroDetailsView.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeHeroDetailsView: View {
    @Environment(AppState.self) private var appState
    let item: BaseItemDto

    /// Showcase slides show the resume bar; the browsing hero does not.
    var showsProgress = false

    @State private var seriesItem: BaseItemDto?

    private var detailsItem: BaseItemDto {
        item.type == .episode ? (seriesItem ?? item) : item
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            TitleLogoView(
                title: item.detailPrimaryLabel,
                logoURL: logoURL,
                maxSize: LayoutMetrics.heroLogoMaxSize
            )
            .frame(height: LayoutMetrics.heroLogoMaxSize.height, alignment: .bottomLeading)

            if let secondary = item.detailSecondaryLabel, item.type != .movie, item.type != .series {
                Text(secondary)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            }

            HStack(spacing: LayoutSpacing.section) {
                MediaFactsLine(facts: facts)
                HomeHeroRatingsLine(detailsItem: detailsItem)
            }

            HomeHeroSummary(item: item)

            if showsProgress, let progress {
                HeroResumeProgress(progress: progress)
                    .frame(width: 360, height: 8)
                    .padding(.top, LayoutSpacing.snug)
            }
        }
        .task(id: item.seriesID ?? item.id) {
            await loadSeriesIfNeeded()
        }
    }

    private var facts: DetailMediaFacts {
        var result = DetailFactsFormatter.facts(for: detailsItem)
        if item.type == .episode, let episode = item.detailEpisodeLabel, !result.tokens.contains(episode) {
            result.tokens.insert(episode, at: 0)
        }
        return result
    }

    private var progress: Double? {
        guard item.userData?.isPlayed != true,
              let position = item.userData?.playbackPositionTicks, position > 0,
              let runtime = item.runTimeTicks, runtime > 0
        else { return nil }
        return min(max(Double(position) / Double(runtime), 0), 1)
    }

    private var logoURL: URL? {
        HomeHeroArtwork.logoURL(
            for: item,
            client: appState.client,
            seriesItem: item.type == .episode ? seriesItem : nil
        )
    }

    @MainActor
    private func loadSeriesIfNeeded() async {
        guard
            item.type == .episode,
            let seriesID = item.seriesID,
            let client = appState.client,
            let userID = appState.currentUser?.id
        else {
            seriesItem = nil
            return
        }
        if seriesItem?.id == seriesID { return }
        let key = "\(appState.activeProfile?.serverURL.absoluteString ?? "")|\(userID)|\(seriesID)"
        if let cached = HomeHeroSeriesCache.items[key] {
            seriesItem = cached
            return
        }
        seriesItem = nil
        guard let fetched = try? await client.send(
            Paths.getItem(itemID: seriesID, userID: userID)
        ).value, !Task.isCancelled, item.seriesID == seriesID else { return }
        HomeHeroSeriesCache.items[key] = fetched
        seriesItem = fetched
    }
}
