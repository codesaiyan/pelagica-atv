//
//  HTTPCaching.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Where the app keeps answers and artwork between requests. Sizes match Sodalite's.
enum HTTPCaching {
    static let answerMemory = 10 * 1024 * 1024
    static let answerDisk = 50 * 1024 * 1024
    static let imageMemory = 8 * 1024 * 1024
    static let imageDisk = 200 * 1024 * 1024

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

    /// Artwork has a session of its own. A request that names the image `tag` names its content,
    /// so a stored copy is taken as it is and never asked for again.
    static let imageSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: imageMemory,
            diskCapacity: imageDisk,
            diskPath: "pelagica-image-cache"
        )
        config.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: config)
    }()

    /// Bytes the two disk stores hold, for the Settings row.
    static var diskUsage: Int {
        let answers = sessionConfiguration.urlCache?.currentDiskUsage ?? 0
        let images = imageSession.configuration.urlCache?.currentDiskUsage ?? 0
        return answers + images
    }

    /// The memory cache goes at once, because it is the one the screen draws from. The two disk
    /// stores are wiped on a background task: the button that got here should not wait on files.
    static func clearAll() {
        ImageMemoryCache.shared.clear()
        let answerCache = sessionConfiguration.urlCache
        let imageCache = imageSession.configuration.urlCache
        Task.detached(priority: .utility) {
            answerCache?.removeAllCachedResponses()
            imageCache?.removeAllCachedResponses()
        }
    }
}
