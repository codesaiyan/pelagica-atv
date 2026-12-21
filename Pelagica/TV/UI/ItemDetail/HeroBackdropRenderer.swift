//
//  HeroBackdropRenderer.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

/// Blending the backdrop's gradients, artwork, overlay and masks live on every
/// frame dropped frames on an Apple TV 4K.
@MainActor
enum HeroBackdropRenderer {
    /// Share of the screen the artwork takes, from the top trailing corner.
    static let artworkShare: CGFloat = 0.66
    private static let artworkDimming: CGFloat = 0.2
    /// The glows and fades are smooth enough to be drawn small and stretched over the screen.
    private static let coverWidth: CGFloat = 480

    private struct CoverKey: Hashable {
        let glowColors: [Color]?
        let background: Color
        let aspectRatio: CGFloat
        let isRightToLeft: Bool
    }

    /// Covers keep their look per input, so a backdrop update with the same inputs does not render again.
    private static var coverCache: [CoverKey: CGImage] = [:]
    private static let coverCacheLimit = 16

    /// Everything drawn over the artwork as one full-screen image: the corner glows,
    /// with a soft hole over the artwork that carries its fades and its dimming.
    static func cover(
        glowColors: [Color]?,
        background: Color,
        aspectRatio: CGFloat,
        isRightToLeft: Bool
    ) async -> CGImage? {
        let key = CoverKey(
            glowColors: glowColors,
            background: background,
            aspectRatio: aspectRatio,
            isRightToLeft: isRightToLeft
        )
        if let cached = coverCache[key] { return cached }
        let size = CGSize(width: coverWidth, height: (coverWidth / max(aspectRatio, 0.1)).rounded())
        let renderer = ImageRenderer(content: HeroBackdropCoverView(
            glowColors: glowColors,
            background: background,
            artworkShare: artworkShare,
            artworkDimming: artworkDimming,
            isRightToLeft: isRightToLeft,
            size: size
        )
        .frame(width: size.width, height: size.height))
        renderer.scale = 1
        renderer.isOpaque = false
        guard let image = renderer.cgImage else { return nil }
        if coverCache.count >= coverCacheLimit {
            coverCache.removeAll()
        }
        coverCache[key] = image
        return image
    }
}
