//
//  ArtworkPrefetcher.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Warms the artwork of the row below the one on screen, so a scroll down draws at once.
///
/// Sodalite's rule is kept: a prefetch may warm only half the image budget, so it can never push
/// out the cards on screen. Nothing runs while a title plays, because the player shares this
/// process budget.
@MainActor
enum ArtworkPrefetcher {
    private static let gate = PrefetchGate.shared

    /// Only the head of a row: a tvOS row shows about seven posters, and the cache drops the oldest
    /// first, so warming more of the row pushes out the cards the viewer is looking at.
    private static let headPerRow = 10

    /// A card decodes to about 2.5 MB, so this is how many warm copies fit in half the budget.
    private static var limit: Int {
        max(ImageMemoryCache.costLimit / 2 / 2_500_000, 0)
    }

    static func warm(
        items: [BaseItemDto],
        client: JellyfinClient,
        pixelWidth: Int,
        pixelHeight: Int,
        isPlayerActive: Bool
    ) {
        guard !isPlayerActive, !items.isEmpty, limit > 0 else { return }
        let urls = items.prefix(min(limit, headPerRow)).compactMap {
            ArtworkURL.card(for: $0, client: client, pixelWidth: pixelWidth, pixelHeight: pixelHeight)
        }
        guard !urls.isEmpty else { return }

        Task { await gate.submit(urls) }
    }
}

/// One warm run at a time. A trigger that lands during a run is folded into one more pass with the
/// newest row, so a fast scroll does not throw away half-warmed cards.
private actor PrefetchGate {
    static let shared = PrefetchGate()

    private var isRunning = false
    private var waiting: [URL]?

    func submit(_ urls: [URL]) async {
        guard !isRunning else {
            waiting = urls
            return
        }
        isRunning = true
        var batch: [URL]? = urls
        while let current = batch {
            batch = nil
            for url in current {
                if ImageMemoryCache.shared.image(for: url) != nil { continue }
                _ = await ImageLoader.load(url)
            }
            batch = waiting
            waiting = nil
        }
        isRunning = false
    }
}
