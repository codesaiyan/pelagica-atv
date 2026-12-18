//
//  ShowcaseHeroView.swift
//  Pelagica
//
//  The showcase hero: the focused title's backdrop fills
//  two thirds of the screen at the top right, fading into the page on the left
//  and bottom, with its logo, metadata, synopsis and ratings pinned above the
//  focused row on the left.
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import OrderedCollections
import SwiftUI
import UIKit

struct ShowcaseHeroView: View {
    @EnvironmentObject private var appState: AppState

    let item: BaseItemDto
    /// The focused row's top, so the copy sits 40 pt above it.
    var rowTop: CGFloat?
    /// Leading safe-area inset, so the copy aligns with the rows.
    var leadingInset: CGFloat = 0
    /// The show, for an episode. Jellyfin leaves genres, year and ratings off
    /// the episode, so the copy takes them from the show.
    @State private var seriesItem: BaseItemDto?
    @State private var backdropImage: UIImage?

    private var detailsItem: BaseItemDto {
        item.type == .episode ? (seriesItem ?? item) : item
    }

    private var hasRatings: Bool {
        detailsItem.communityRating != nil || detailsItem.criticRating != nil
    }

    var body: some View {
        GeometryReader { proxy in
            let artWidth = proxy.size.width * PelagicaTheme.showcaseArtWidthFraction
            let artHeight = artWidth * 9 / 16
            ZStack(alignment: .topTrailing) {
                PelagicaBackground()

                if let backdropImage {
                    Image(uiImage: backdropImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: artWidth, height: artHeight)
                        .clipped()
                        // Browse fade: the picture melts into the page on the
                        // left and at the bottom instead of ending at a hard edge.
                        .mask(browseFade)
                        .overlay(legibilityScrim)
                }

                details
                    .frame(width: PelagicaTheme.showcaseColumnWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, PelagicaTheme.screenInset + leadingInset)
                    .padding(.bottom, bottomInset(proxy: proxy))
            }
        }
        .ignoresSafeArea()
        .task(id: backdropURL) {
            guard let url = backdropURL, let request = ArtworkImage.request(for: url) else {
                backdropImage = nil
                return
            }
            let task = ImagePipeline.shared.imageTask(with: request)
            task.priority = .high
            guard let image = try? await task.image, !Task.isCancelled else { return }
            backdropImage = image
        }
        .task(id: item.seriesID ?? item.id) {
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
            if let cached = ShowcaseSeriesCache.items[key] {
                seriesItem = cached
                return
            }
            seriesItem = nil
            guard let fetched = try? await client.send(
                Paths.getItem(itemID: seriesID, userID: userID)
            ).value, !Task.isCancelled, item.seriesID == seriesID else { return }
            if ShowcaseSeriesCache.items.count >= 100 {
                _ = ShowcaseSeriesCache.items.removeFirst()
            }
            ShowcaseSeriesCache.items[key] = fetched
            seriesItem = fetched
        }
    }

    /// Distance from the screen bottom to the copy's last line: the pinned row's
    /// peek, the gap under it, the row itself, and the 40 pt column gap.
    private func bottomInset(proxy: GeometryProxy) -> CGFloat {
        guard let rowTop else {
            return PelagicaTheme.rowsBottomPeek + PelagicaTheme.rowSpacing + PelagicaTheme.showcaseColumnGap
        }
        return proxy.frame(in: .global).maxY - rowTop + PelagicaTheme.showcaseColumnGap
    }

    /// The browse dissolve mask: a leading feather into the page plus a
    /// vertical melt that starts at 55% of the picture's height.
    private var browseFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .white.opacity(0.18), location: 0.12),
                .init(color: .white.opacity(0.6), location: 0.25),
                .init(color: .white.opacity(0.92), location: 0.36),
                .init(color: .white, location: 0.42),
                .init(color: .white, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: .white, location: 0.55),
                    .init(color: .white.opacity(0.72), location: 0.55 + 0.45 * 0.32),
                    .init(color: .white.opacity(0.36), location: 0.55 + 0.45 * 0.60),
                    .init(color: .white.opacity(0.10), location: 0.55 + 0.45 * 0.83),
                    .init(color: .clear, location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    /// Browse legibility wash: a light leading shade only.
    private var legibilityScrim: some View {
        LinearGradient(
            colors: [.black.opacity(0.4), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .allowsHitTesting(false)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: PelagicaTheme.heroColumnSpacing) {
            if let logoURL {
                LazyImage(request: ArtworkImage.request(for: logoURL)) { state in
                    if let image = state.image {
                        image.resizable().scaledToFit()
                    } else {
                        titleText
                    }
                }
                .frame(
                    width: PelagicaTheme.showcaseLogoWidth,
                    height: PelagicaTheme.showcaseLogoHeight,
                    alignment: .bottomLeading
                )
                .padding(.bottom, 6)
            } else {
                titleText
            }

            if let text = HeroCopy.metadataText(for: detailsItem) {
                Text(text)
                    .font(.system(size: PelagicaTheme.heroMetadataSize, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(maxWidth: PelagicaTheme.showcaseDescriptionWidth, alignment: .leading)
            }

            overviewText

            HeroRatingsRow(item: detailsItem)
        }
    }

    private var titleText: some View {
        Text(item.seriesName ?? item.name ?? "")
            .font(.system(size: PelagicaTheme.heroTitleSize, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .padding(.bottom, 6)
    }

    private var overviewText: some View {
        Text(item.overview ?? "")
            .font(.system(size: PelagicaTheme.heroDescriptionSize))
            .lineSpacing(PelagicaTheme.heroDescriptionLineSpacing)
            .foregroundStyle(.white)
            // Showcase: the ratings row takes the room of two lines, so
            // the synopsis keeps one line when there are ratings, else three.
            .lineLimit(hasRatings ? 1 : PelagicaTheme.heroDescriptionLines)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: PelagicaTheme.showcaseDescriptionWidth, alignment: .topLeading)
    }

    private var backdropURL: URL? {
        // An episode uses its show's backdrop, as the Continue Watching card does.
        let source = ItemImages.backdropLandscape(item)
        return ItemImages.url(source, client: appState.client, width: 1920, height: 1080)
    }

    private var logoURL: URL? {
        guard let client = appState.client else { return nil }
        if let id = item.id, let tag = item.imageTags?["Logo"] {
            return ItemImages.url(
                ItemImages.Source(itemID: id, type: .logo, tag: tag),
                client: client, width: 800
            )
        }
        if let id = item.parentLogoItemID, let tag = item.parentLogoImageTag {
            return ItemImages.url(
                ItemImages.Source(itemID: id, type: .logo, tag: tag),
                client: client, width: 800
            )
        }
        return nil
    }
}

@MainActor
private enum ShowcaseSeriesCache {
    static var items: OrderedDictionary<String, BaseItemDto> = [:]
}
