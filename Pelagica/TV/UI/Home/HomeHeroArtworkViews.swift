//
//  HomeHeroArtworkViews.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

// MARK: - Artwork URLs

/// Builds the hero artwork URLs so the views and the prefetcher use the same requests.
nonisolated enum HomeHeroArtwork {
    /// Box sets have no backdrop image, so the browsing hero shows their primary
    /// image as the backdrop fallback.
    static func backdropSource(for item: BaseItemDto) -> ItemImages.Source? {
        if let backdrop = ItemImages.backdropLandscape(item) { return backdrop }
        guard item.type == .boxSet,
              let id = item.id,
              let tag = item.imageTags?["Primary"] else { return nil }
        return ItemImages.Source(itemID: id, type: .primary, tag: tag)
    }

    static func backdropURL(for item: BaseItemDto?, client: JellyfinClient?) -> URL? {
        guard let item, let client else { return nil }
        return ItemImages.url(
            backdropSource(for: item),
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

    /// Loads the hero backdrop and logo into the image cache before the hero
    /// shows the item, so both images render in the same frame.
    static func preload(for item: BaseItemDto, client: JellyfinClient?) async {
        let requests = prefetchRequests(for: [item], client: client)
        await withTaskGroup(of: Void.self) { group in
            for request in requests {
                group.addTask {
                    var request = request
                    request.priority = .high
                    _ = try? await ImagePipeline.shared.image(for: request)
                }
            }
        }
    }
}

// MARK: - Backdrop
