//
//  HTTPCaching.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Nuke

/// Where the app keeps answers and artwork between requests.
nonisolated enum HTTPCaching {
    static let answerMemory = 10 * 1024 * 1024
    static let answerDisk = 50 * 1024 * 1024

    /// Every server answer goes through this policy: freshness stays the server's call, and an
    /// unchanged payload comes back as a 304 stub instead of the whole body.
    static let sessionConfiguration: URLSessionConfiguration = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: answerMemory,
            diskCapacity: answerDisk,
            diskPath: "pelagica-http-cache"
        )
        config.requestCachePolicy = .reloadRevalidatingCacheData
        config.httpMaximumConnectionsPerHost = 6
        return config
    }()

    /// One session for trickplay sprite downloads, so the prefetch reuses connections and cache entries.
    static let session: URLSession = URLSession(configuration: sessionConfiguration)

    /// Bytes the disk stores hold, for the Settings row. The image cache reads disk metadata,
    /// so this runs off the main actor.
    @concurrent nonisolated static func diskUsage() async -> Int {
        let answers = sessionConfiguration.urlCache?.currentDiskUsage ?? 0
        let images = (ImagePipeline.shared.configuration.dataCache as? DataCache)?.totalSize ?? 0
        return answers + images
    }

    /// Nuke clears its memory cache at once. The disk stores are wiped on a background task:
    /// the button that got here should not wait on files. The old image `URLCache` is also
    /// cleared once, so files from older versions do not stay behind.
    @concurrent nonisolated static func clearAll() async {
        ImagePipeline.shared.cache.removeAll()
        let answerCache = sessionConfiguration.urlCache
        Task.detached(priority: .utility) {
            answerCache?.removeAllCachedResponses()
            URLCache(memoryCapacity: 0, diskCapacity: 0, diskPath: "pelagica-image-cache")
                .removeAllCachedResponses()
        }
    }
}
