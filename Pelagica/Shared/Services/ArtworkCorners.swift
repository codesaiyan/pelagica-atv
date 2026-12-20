//
//  ArtworkCorners.swift
//  Pelagica
//

import UIKit

/// The four corner colours of an artwork, in the order top left, top right, bottom right, bottom
/// left. A detail page paints its background from them, so the page carries the title's palette.
nonisolated enum ArtworkCorners {
    @concurrent static func colors(of image: UIImage) async -> [UIColor] {
        guard let cgImage = image.cgImage else { return [] }
        let width = 4
        let height = 4
        let bytesPerPixel = 4
        var data = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        guard let context = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerPixel * width,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        func color(column: Int, row: Int) -> UIColor {
            let offset = (row * width + column) * bytesPerPixel
            return UIColor(
                red: CGFloat(data[offset]) / 255,
                green: CGFloat(data[offset + 1]) / 255,
                blue: CGFloat(data[offset + 2]) / 255,
                alpha: 1
            )
        }

        return [
            color(column: 0, row: height - 1),
            color(column: width - 1, row: height - 1),
            color(column: width - 1, row: 0),
            color(column: 0, row: 0)
        ]
    }
}
