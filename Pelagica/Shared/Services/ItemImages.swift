//
//  ItemImages.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

/// Picks which image of an item to show and builds its URL, so every platform falls back the same way.
nonisolated enum ItemImages {
    struct Source {
        let itemID: String
        let type: ImageType
        let tag: String?
    }

    static func backdrop(_ item: BaseItemDto) -> Source? {
        guard let id = item.id, let tag = item.backdropImageTags?.first else { return nil }
        return Source(itemID: id, type: .backdrop, tag: tag)
    }

    /// Backdrop art only: the item's own, else the parent's, which is how an episode gets its
    /// show's backdrop. Continue Watching asks for this, so the still, the thumb and the poster
    /// are never requested for those cards.
    static func backdropLandscape(_ item: BaseItemDto) -> Source? {
        if let own = backdrop(item) { return own }
        guard
            item.type == .episode,
            let id = item.parentBackdropItemID,
            let tag = item.parentBackdropImageTags?.first
        else { return nil }
        return Source(itemID: id, type: .backdrop, tag: tag)
    }

    static func url(_ source: Source?, client: JellyfinClient?, width: Int, height: Int? = nil) -> URL? {
        guard let source, let client else { return nil }
        let request = Paths.getItemImage(
            itemID: source.itemID,
            imageType: source.type.rawValue,
            parameters: .init(fillWidth: width, fillHeight: height, tag: source.tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
}
