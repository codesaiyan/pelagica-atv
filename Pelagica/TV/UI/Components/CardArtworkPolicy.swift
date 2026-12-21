//
//  CardArtworkPolicy.swift
//  Pelagica
//

import CoreGraphics
import Foundation
import JellyfinAPI

/// Pure artwork source and pixel sizing for the main card types.
nonisolated enum CardArtworkPolicy {
    static func posterURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: CGFloat,
        displayScale: CGFloat,
        aspectRatio: CGFloat
    ) -> URL? {
        guard let client else { return nil }
        let height = width / aspectRatio
        let pixelWidth = Int((width * displayScale).rounded())
        let pixelHeight = Int((height * displayScale).rounded())
        return ArtworkURL.card(
            for: item,
            client: client,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight
        )
    }

    static func landscapeURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: CGFloat,
        displayScale: CGFloat,
        aspectRatio: CGFloat
    ) -> URL? {
        guard let client else { return nil }
        let height = width / aspectRatio
        let pixelWidth = Int((width * displayScale).rounded())
        let pixelHeight = Int((height * displayScale).rounded())
        return ItemImages.url(
            ItemImages.backdropLandscape(item),
            client: client,
            width: pixelWidth,
            height: pixelHeight
        )
    }
}
