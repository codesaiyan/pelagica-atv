//
//  HomeHeroArtworkViews.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

enum HomeHeroMode {
    /// The hero fills the screen with the featured titles.
    case showcase
    /// Focus is in the rows and the hero follows the focused card.
    case browsing
}

enum HomeHeroButton: Hashable {
    case details
    case watchlist
    case next
    case leftGuard
    case rightGuard
}

// MARK: - Artwork URLs

/// Builds the hero artwork URLs so the views and the prefetcher use the same requests.
enum HomeHeroArtwork {
    static func backdropURL(for item: BaseItemDto?, client: JellyfinClient?) -> URL? {
        guard let item, let client else { return nil }
        return ItemImages.url(
            ItemImages.backdropLandscape(item),
            client: client,
            width: 1920,
            height: 1080
        )
    }

    static func logoURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        seriesItem: BaseItemDto? = nil
    ) -> URL? {
        guard let client else { return nil }
        let detailsItem = item.type == .episode ? (seriesItem ?? item) : item
        let sources = item.type == .episode ? [detailsItem, item] : [item]
        for source in sources {
            if let id = source.id, let tag = source.imageTags?["Logo"] {
                return ItemImages.url(
                    ItemImages.Source(itemID: id, type: .logo, tag: tag),
                    client: client,
                    width: 800
                )
            }
        }
        if let id = item.parentLogoItemID, let tag = item.parentLogoImageTag {
            return ItemImages.url(
                ItemImages.Source(itemID: id, type: .logo, tag: tag),
                client: client,
                width: 800
            )
        }
        return nil
    }

    static func prefetchRequests(for items: [BaseItemDto], client: JellyfinClient?) -> [ImageRequest] {
        items.flatMap { item in
            [
                backdropURL(for: item, client: client),
                logoURL(for: item, client: client)
            ]
            .compactMap { ArtworkImage.request(for: $0) }
        }
    }
}

// MARK: - Backdrop

/// Loads the backdrop the way Pelagica already does: one image, no crossfade layers.
struct HomeBackdropView: View {
    @Environment(AppState.self) private var appState
    let item: BaseItemDto?

    private var request: ImageRequest? {
        HomeHeroArtwork.backdropURL(for: item, client: appState.client)
            .flatMap { ArtworkImage.request(for: $0) }
    }

    var body: some View {
        ZStack {
            Color.black
            LazyImage(request: request) { state in
                if let image = state.image {
                    image
                        .resizable()
                        .scaledToFill()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transaction { $0.disablesAnimations = true }
    }
}

/// One small cached cover image instead of two live gradient layers.
struct HomeHeroScrim: View {
    var body: some View {
        Group {
            if let cover = Self.cover {
                Image(decorative: cover, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.black.opacity(0.35)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @MainActor private static let cover: CGImage? = {
        let renderer = ImageRenderer(content: HomeHeroScrimCover())
        renderer.scale = 1
        return renderer.cgImage
    }()
}

private struct HomeHeroScrimCover: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black, .black.opacity(0.55), .clear],
                startPoint: .bottom,
                endPoint: .top
            )
            LinearGradient(
                colors: [.black.opacity(0.85), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .frame(width: 480, height: 270)
    }
}
