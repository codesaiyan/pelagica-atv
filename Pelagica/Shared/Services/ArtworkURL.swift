//
//  ArtworkURL.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Builds the artwork URL a card asks for. The prefetcher uses the same builder, so a warmed
/// copy is the one the card will look for.
nonisolated enum ArtworkURL {
    /// Shared card sizes, so Home, grids and prefetching ask for the same cache key.
    private static let cardBuckets = [160, 240, 320, 400, 480, 640, 800, 960, 1280, 1920, 2560, 3840]

    static func card(
        for item: BaseItemDto,
        client: JellyfinClient,
        pixelWidth: Int,
        pixelHeight: Int
    ) -> URL? {
        guard let id = item.id else { return nil }
        let width = bucket(pixelWidth)
        let height = bucket(pixelHeight)

        // `maxWidth` / `maxHeight` ask for a cap on the longest side, which is what the server expects
        // here. `quality` trims the file. A server that honours neither still sends the
        // original, so `ArtworkImage` also caps the decode at the size asked for here.
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(
                maxWidth: width,
                maxHeight: height,
                quality: 90,
                tag: item.imageTags?["Primary"]
            )
        )
        return client.url(with: request, queryAPIKey: true)
    }

    private static func bucket(_ value: Int) -> Int {
        cardBuckets.first { $0 >= value } ?? value
    }
}
