//
//  ScrubPreview.swift
//  Pelagica
//

import CoreGraphics

/// Layout math for the scrub preview card.
nonisolated enum ScrubPreview {
    static let cardWidth: CGFloat = 320

    /// Preview height at the fixed card width from the frame's own aspect, so a 4:3 frame stays
    /// 4:3 instead of stretching to 16:9. Clamped; degenerate frames use 16:9.
    static func previewImageHeight(for image: CGImage) -> CGFloat {
        guard image.width > 0, image.height > 0 else { return cardWidth * 9 / 16 }
        let height = cardWidth * CGFloat(image.height) / CGFloat(image.width)
        return min(max(height, cardWidth * 9 / 21), cardWidth)
    }

    static func previewSize(thumbnailWidth: Int, thumbnailHeight: Int) -> CGSize {
        let aspect: CGFloat = if thumbnailWidth > 0, thumbnailHeight > 0 {
            CGFloat(thumbnailWidth) / CGFloat(thumbnailHeight)
        } else {
            16 / 9
        }
        let height = min(max(cardWidth / aspect, cardWidth * 9 / 21), cardWidth)
        return CGSize(width: cardWidth, height: height)
    }
}
