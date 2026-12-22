//
//  TrickplayRendition.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// One size of the scrub thumbnails a server generated. A tile image is a sprite of
/// `tileWidth` x `tileHeight` thumbnails, each `width` x `height`, one every `interval`.
nonisolated struct TrickplayRendition: Sendable, Equatable, Hashable {
    let width: Int
    let height: Int
    let tileWidth: Int
    let tileHeight: Int
    let thumbnailCount: Int
    let interval: Duration
    let bandwidth: Int?
}

/// Media source id -> renditions. A key that is not a positive number is left out.
/// Sorted by width, so a tie picks the smaller rendition every time.
nonisolated func jellyfinTrickplayRenditions(
    _ manifest: [String: [String: TrickplayInfoDto]]?
) -> [String: [TrickplayRendition]]? {
    manifest?.mapValues { renditions in
        renditions.compactMap { key, value -> TrickplayRendition? in
            guard let width = Int(key), width > 0,
                  let height = value.height, let tileWidth = value.tileWidth,
                  let tileHeight = value.tileHeight, let thumbnailCount = value.thumbnailCount,
                  let interval = value.interval
            else { return nil }
            return TrickplayRendition(
                width: width,
                height: height,
                tileWidth: tileWidth,
                tileHeight: tileHeight,
                thumbnailCount: thumbnailCount,
                interval: .milliseconds(interval),
                bandwidth: value.bandwidth
            )
        }
        .sorted { $0.width < $1.width }
    }
}
