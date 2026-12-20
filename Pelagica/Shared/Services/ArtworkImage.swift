//
//  ArtworkImage.swift
//  Pelagica
//

import Foundation
import Nuke

/// The one place that configures Nuke and builds artwork requests.
nonisolated enum ArtworkImage {
    static func configure() {
        _ = configureOnce
    }

    /// Builds the request every view and prefetcher uses for the same URL.
    static func request(for url: URL?) -> ImageRequest? {
        guard let url else { return nil }
        var request = ImageRequest(url: url)
        if let maxPixel = maxPixelSize(from: url) {
            request.thumbnail = .init(maxPixelSize: CGFloat(maxPixel))
        }
        return request
    }

    private static let configureOnce: Void = {
        let cache = ImageCache.shared
        cache.costLimit = memoryCostLimit
        cache.countLimit = 250

        var configuration = ImagePipeline.Configuration.withDataCache(
            name: "app.pelagica.atv.artwork",
            sizeLimit: 200 * 1024 * 1024
        )
        configuration.dataCachePolicy = .automatic
        configuration.isAnimatedImageParsingEnabled = false
        configuration.makeImageDecoder = { context in
            CompletenessCheckingDecoder(context: context)
        }
        ImagePipeline.shared = ImagePipeline(configuration: configuration, delegate: CacheGuard())
    }()

    /// Budget: 75 MB per GB of RAM, between 150 MB and 300 MB. The budget is a share
    /// of what jetsam allows the process, not of the whole RAM.
    private static var memoryCostLimit: Int {
        let gigabytes = (Double(ProcessInfo.processInfo.physicalMemory) / Double(1 << 30)).rounded()
        let budget = Int(gigabytes) * 75_000_000
        return min(max(budget, 150_000_000), 300_000_000)
    }

    /// The server ignores the size query and sends the original, so the URL size also caps decode.
    private static func maxPixelSize(from url: URL) -> Int? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = items
            .filter { item in
                item.name == "fillWidth" || item.name == "maxWidth"
                    || item.name == "fillHeight" || item.name == "maxHeight"
            }
            .compactMap { $0.value.flatMap(Int.init) }
        return values.max()
    }
}

/// Rejects a half-written Jellyfin image before Nuke decodes and displays it.
private struct CompletenessCheckingDecoder: ImageDecoding {
    private let base: ImageDecoders.Default

    init?(context: ImageDecodingContext) {
        guard let base = ImageDecoders.Default(context: context) else { return nil }
        self.base = base
    }

    func decode(_ data: Data) throws -> ImageContainer {
        guard ImagePayload.isComplete(data) else { throw IncompleteArtworkError() }
        return try base.decode(data)
    }
}

private struct IncompleteArtworkError: Error {}

/// Stops an incomplete payload from entering Nuke's disk and memory caches.
private final class CacheGuard {}

extension CacheGuard: ImagePipeline.Delegate {
    @ImagePipelineActor
    func willCache(
        data: Data,
        image: ImageContainer?,
        for request: ImageRequest,
        pipeline: ImagePipeline
    ) async -> Data? {
        ImagePayload.isComplete(data) ? data : nil
    }
}
