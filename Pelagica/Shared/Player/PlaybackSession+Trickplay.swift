//
//  PlaybackSession+Trickplay.swift
//  Pelagica
//

import AetherEngine
import CoreGraphics
import Foundation
import Get
import JellyfinAPI

extension PlaybackSession {
    /// Use server trickplay only when the user opted in and the item actually has tiles.
    nonisolated static func shouldUseServerTrickplay(preferServer: Bool, tileSet: TrickplayTileSet?) -> Bool {
        preferServer && tileSet != nil
    }

    nonisolated static func shouldFetchTrickplay(
        showScrubPreview: Bool,
        preferServer: Bool,
        hasTrickplay: Bool
    ) -> Bool {
        showScrubPreview && preferServer && !hasTrickplay
    }

    /// Server trickplay tiles when the user prefers them and the item carries a manifest; the
    /// on-device extractor and cache stills otherwise. One owner, because a late trickplay fetch
    /// has to re-run the same decision.
    func configureScrubPreview(mediaSource: MediaSourceInfo, sourceID: String, client: JellyfinClient) {
        let preferences = appState?.playbackPreferences
        let enabled = preferences?.showScrubPreview ?? true
        let preferServer = preferences?.preferServerTrickplay ?? true
        let tileSet = TrickplayTileSet(
            trickplay: jellyfinTrickplayRenditions(currentItem.trickplay),
            mediaSourceID: sourceID,
            targetWidth: 320
        )
        if Self.shouldUseServerTrickplay(preferServer: preferServer, tileSet: tileSet), let tileSet {
            shutdownFrameExtractor()
            let itemID = currentItem.id ?? ""
            let store = TrickplayTileStore(tileSet: tileSet) { index in
                Self.trickplayTileURL(itemID: itemID, width: tileSet.width, tileIndex: index, client: client)
            }
            scrubPreview.configure(serverTiles: store, enabled: enabled)
            if enabled {
                store.prefetch(after: .seconds(3)) { [weak self] in
                    self?.controller.currentSeconds ?? 0
                }
            }
        } else {
            let stillsURL = Self.stillsURL(
                itemID: currentItem.id,
                mediaSource: mediaSource,
                sourceID: sourceID,
                playSessionID: currentPlaySessionID,
                client: client
            )
            shutdownFrameExtractor()
            frameExtractor = stillsURL.flatMap { controller.engine?.makeFrameExtractor(url: $0) }
            configureLocalScrubPreview(enabled: enabled)
        }
    }

    func resetScrubPreview() {
        scrubPreview.reset()
        shutdownFrameExtractor()
        isScrubPreviewActive = false
    }

    func handleScrubPreviewPosition(_ seconds: TimeInterval?) {
        guard let seconds else {
            isScrubPreviewActive = false
            scrubPreview.clear()
            return
        }
        if !isScrubPreviewActive {
            isScrubPreviewActive = true
            scrubPreview.prewarm()
        }
        let duration = controller.durationSeconds
        guard duration > 0 else { return }
        scrubPreview.update(fraction: Float(seconds / duration), durationSeconds: duration)
    }

    /// Call from `.task(id: currentMediaSourceID)`. A slim launch item carries no trickplay
    /// manifest, so ask the server for the field when playback starts.
    func loadTrickplay() async {
        let preferences = appState?.playbackPreferences
        guard Self.shouldFetchTrickplay(
            showScrubPreview: preferences?.showScrubPreview ?? true,
            preferServer: preferences?.preferServerTrickplay ?? true,
            hasTrickplay: currentItem.trickplay != nil
        ) else { return }
        guard let client, let itemID = currentItem.id, let mediaSourceID = currentMediaSourceID,
              let userID else { return }
        let request = Paths.userItems(userID: userID, parameters: .init(
            fields: [.trickplay],
            ids: [itemID]
        ))
        guard let fetched = try? await client.send(request).value,
              !Task.isCancelled,
              currentItem.id == itemID,
              currentMediaSourceID == mediaSourceID,
              let manifest = fetched.items?.first(where: { $0.id == itemID })?.trickplay
        else { return }
        currentItem.trickplay = manifest
        guard let mediaSource = currentMediaSource else { return }
        configureScrubPreview(mediaSource: mediaSource, sourceID: mediaSourceID, client: client)
    }

    /// The tile URL carries the token under both names: older servers read `api_key`, current
    /// servers read `ApiKey`.
    static func trickplayTileURL(
        itemID: String,
        width: Int,
        tileIndex: Int,
        client: JellyfinClient
    ) -> URL? {
        let request = Paths.getTrickplayTileImage(itemID: itemID, width: width, index: tileIndex)
        guard let url = client.url(with: request),
              let token = client.accessToken,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "api_key", value: token))
        items.append(URLQueryItem(name: "ApiKey", value: token))
        components.queryItems = items
        return components.url
    }

    private static func stillsURL(
        itemID: String?,
        mediaSource: MediaSourceInfo,
        sourceID: String,
        playSessionID: String?,
        client: JellyfinClient
    ) -> URL? {
        guard let itemID else { return nil }
        let request = Paths.getVideoStream(itemID: itemID, parameters: .init(
            container: mediaSource.container,
            isStatic: true,
            playSessionID: playSessionID,
            mediaSourceID: sourceID
        ))
        return client.url(with: request, queryAPIKey: true)
    }

    private func configureLocalScrubPreview(enabled: Bool) {
        typealias RefinedThumbnail = (Double, Int, @escaping @Sendable () -> Bool) async -> CGImage?
        let controller = controller
        let cacheThumbnail: (Double, Int) async -> CGImage? = { [weak controller] seconds, maxWidth in
            guard let engine = controller?.engine, engine.supportsCacheBackedStills else { return nil }
            return await engine.scrubThumbnail(atSeconds: seconds, maxWidth: maxWidth)
        }
        // Paused only: this decode runs up to a whole GOP, and a second decoder beside a playing
        // 4K title is what failed the player's own frames on older hardware.
        let refinedThumbnail: RefinedThumbnail = { [weak controller] seconds, maxWidth, isCancelled in
            guard let controller, !controller.isPlaying,
                  let engine = controller.engine, engine.supportsCacheBackedStills else { return nil }
            return await engine.scrubPreviewFrame(
                atSeconds: seconds,
                refined: true,
                maxWidth: maxWidth,
                isCancelled: isCancelled
            )?.image
        }
        // Sources whose colour only the system compositor applies come through a view instead.
        let viewPreview: (Double, AetherScrubPreviewView) async -> Bool = { [weak controller] seconds, view in
            guard let engine = controller?.engine, engine.scrubPreviewDrawsInView else { return false }
            return await engine.showScrubPreview(atSeconds: seconds, in: view) != nil
        }
        scrubPreview.configure(
            extractor: frameExtractor,
            cacheThumbnail: cacheThumbnail,
            refinedThumbnail: refinedThumbnail,
            viewPreview: viewPreview,
            releaseDecoders: { [weak controller] in
                await controller?.engine?.releaseScrubPreviewDecoders()
            },
            enabled: enabled
        )
    }

    private func shutdownFrameExtractor() {
        let extractor = frameExtractor
        frameExtractor = nil
        Task { await extractor?.shutdown() }
    }
}
