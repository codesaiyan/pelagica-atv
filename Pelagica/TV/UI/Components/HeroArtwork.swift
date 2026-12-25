//
//  HeroArtwork.swift
//  Pelagica
//

import CoreGraphics
import Foundation
import Get
import JellyfinAPI
import Nuke
import SwiftUI

/// The one place that builds hero artwork URLs and loads the pair together,
/// so the backdrop and the logo appear in the same frame.
enum HeroArtwork {
    /// Artwork sizes per screen. Home and detail share one size so the same
    /// image is requested and cached once.
    struct Size: Equatable {
        let backdropWidth: Int
        let backdropHeight: Int
        let logoWidth: Int

        static let home = Size(backdropWidth: 1920, backdropHeight: 1080, logoWidth: 800)
        static let detail = Size(backdropWidth: 1920, backdropHeight: 1080, logoWidth: 800)
    }

    struct URLs: Equatable {
        let backdrop: URL?
        let logo: URL?

        /// Same URLs mean the same images, so the hero does not load again.
        var key: String {
            "\(backdrop?.absoluteString ?? "none")|\(logo?.absoluteString ?? "none")"
        }
    }

    struct Pair {
        let key: String
        let backdrop: CGImage?
        let logo: CGImage?
    }

    // MARK: - URLs

    static func urls(
        for item: BaseItemDto?,
        seriesItem: BaseItemDto? = nil,
        client: JellyfinClient?,
        size: Size
    ) -> URLs {
        URLs(
            backdrop: backdropURL(for: item, seriesItem: seriesItem, client: client, size: size),
            logo: logoURL(for: item, seriesItem: seriesItem, client: client, size: size)
        )
    }

    /// Episodes and seasons show the series image, never their own.
    static func backdropURL(
        for item: BaseItemDto?,
        seriesItem: BaseItemDto? = nil,
        client: JellyfinClient?,
        size: Size
    ) -> URL? {
        guard let item, let client else { return nil }
        if item.type == .episode || item.type == .season {
            if let seriesItem, let source = backdropSource(for: seriesItem) {
                return ItemImages.url(
                    source,
                    client: client,
                    width: size.backdropWidth,
                    height: size.backdropHeight
                )
            }
            if let id = item.parentBackdropItemID, let tag = item.parentBackdropImageTags?.first {
                return ItemImages.url(
                    ItemImages.Source(itemID: id, type: .backdrop, tag: tag),
                    client: client,
                    width: size.backdropWidth,
                    height: size.backdropHeight
                )
            }
            if let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag {
                return ItemImages.url(
                    ItemImages.Source(itemID: seriesID, type: .primary, tag: tag),
                    client: client,
                    width: size.backdropWidth,
                    height: size.backdropHeight
                )
            }
            return nil
        }
        return ItemImages.url(
            backdropSource(for: item),
            client: client,
            width: size.backdropWidth,
            height: size.backdropHeight
        )
    }

    /// Episodes and seasons show the series logo, never their own or the season's.
    static func logoURL(
        for item: BaseItemDto?,
        seriesItem: BaseItemDto? = nil,
        client: JellyfinClient?,
        size: Size
    ) -> URL? {
        guard let item, let client else { return nil }
        if item.type == .episode || item.type == .season {
            if let seriesItem, let id = seriesItem.id, let tag = seriesItem.imageTags?["Logo"] {
                return logoURL(itemID: id, tag: tag, client: client, size: size)
            }
            if let id = item.parentLogoItemID, let tag = item.parentLogoImageTag,
               item.seriesID == nil || id == item.seriesID {
                return logoURL(itemID: id, tag: tag, client: client, size: size)
            }
            return nil
        }
        guard let id = item.id, let tag = item.imageTags?["Logo"] else { return nil }
        return logoURL(itemID: id, tag: tag, client: client, size: size)
    }

    private static func logoURL(itemID: String, tag: String, client: JellyfinClient, size: Size) -> URL? {
        ItemImages.url(
            ItemImages.Source(itemID: itemID, type: .logo, tag: tag),
            client: client,
            width: size.logoWidth
        )
    }

    /// The item's own backdrop, else its primary image.
    static func backdropSource(for item: BaseItemDto) -> ItemImages.Source? {
        if let backdrop = ItemImages.backdrop(item) { return backdrop }
        guard let id = item.id, let tag = item.imageTags?["Primary"] else { return nil }
        return ItemImages.Source(itemID: id, type: .primary, tag: tag)
    }

    // MARK: - Loading

    /// Loads the backdrop and the logo together. Both finish before the pair
    /// returns, so they can swap into the hero in one step.
    static func load(_ urls: URLs) async -> Pair {
        async let backdrop = image(for: urls.backdrop)
        async let logo = logoImage(for: urls.logo)
        let (backdropImage, logoImage) = await (backdrop, logo)
        return Pair(key: urls.key, backdrop: backdropImage, logo: logoImage)
    }

    /// Starts loading the same pair the hero will use. Callers cancel the task
    /// when focus moves, so fast swipes do not pile up downloads.
    static func warm(
        for item: BaseItemDto?,
        client: JellyfinClient?,
        userID: String?,
        serverKey: String,
        mirror: MirrorCoordinator?
    ) async {
        guard let item, let client else { return }
        let seriesItem = await resolveSeriesItem(
            for: item,
            client: client,
            userID: userID,
            serverKey: serverKey,
            mirror: mirror
        )
        guard !Task.isCancelled else { return }
        let urls = urls(for: item, seriesItem: seriesItem, client: client, size: .home)
        guard urls.backdrop != nil || urls.logo != nil else { return }
        _ = await load(urls)
    }

    private static func logoImage(for url: URL?) async -> CGImage? {
        guard let image = await image(for: url) else { return nil }
        return await trimTransparentEdges(of: image)
    }

    private static func image(for url: URL?) async -> CGImage? {
        guard var request = ArtworkImage.request(for: url) else { return nil }
        request.priority = .high
        guard let image = try? await ImagePipeline.shared.image(for: request) else { return nil }
        return image.cgImage
    }

    /// Jellyfin logo images can include different transparent margins, so trim
    /// them to the visible artwork before aligning the logo with the copy.
    @concurrent nonisolated static func trimTransparentEdges(of image: CGImage) async -> CGImage {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return image }
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let threshold: UInt8 = 8
        var minX = width, minY = height, maxX = -1, maxY = -1
        for pixelY in 0..<height {
            let rowStart = pixelY * bytesPerRow
            for pixelX in 0..<width where pixels[rowStart + pixelX * 4 + 3] > threshold {
                if pixelX < minX { minX = pixelX }
                if pixelX > maxX { maxX = pixelX }
                if pixelY < minY { minY = pixelY }
                if pixelY > maxY { maxY = pixelY }
            }
        }
        guard minX <= maxX, minY <= maxY else { return image }
        guard minX > 0 || minY > 0 || maxX < width - 1 || maxY < height - 1 else { return image }
        let cropRect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        return image.cropping(to: cropRect) ?? image
    }

    // MARK: - Series

    /// The series item for an episode or season, from the session cache, the mirror,
    /// or the server. An API answer is saved to both the cache and the mirror.
    static func resolveSeriesItem(
        for item: BaseItemDto,
        client: JellyfinClient?,
        userID: String?,
        serverKey: String,
        mirror: MirrorCoordinator? = nil
    ) async -> BaseItemDto? {
        guard item.type == .episode || item.type == .season,
              let seriesID = item.seriesID,
              let client,
              let userID else { return nil }
        let key = "\(serverKey)|\(userID)|\(seriesID)"
        if let cached = HeroSeriesCache.item(for: key) { return cached }
        if let local = await mirror?.item(id: seriesID), local.type == .series {
            guard !Task.isCancelled else { return nil }
            HeroSeriesCache.store(local, for: key)
            return local
        }
        guard let fetched = try? await client.send(
            Paths.userItem(itemID: seriesID, userID: userID)
        ).value, !Task.isCancelled else { return nil }
        HeroSeriesCache.store(fetched, for: key)
        await mirror?.enrichItem(fetched)
        return fetched
    }
}
