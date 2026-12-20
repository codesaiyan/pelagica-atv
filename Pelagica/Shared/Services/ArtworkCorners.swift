//
//  ArtworkCorners.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

/// The four corner colours of an artwork, in the order top left, top right, bottom right, bottom
/// left. A detail page paints its background from them, so the page carries the title's palette.
nonisolated enum ArtworkCorners {
    @concurrent static func colors(of image: CGImage) async -> [Color] {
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
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        func color(column: Int, row: Int) -> Color {
            let offset = (row * width + column) * bytesPerPixel
            return Color(
                red: Double(data[offset]) / 255,
                green: Double(data[offset + 1]) / 255,
                blue: Double(data[offset + 2]) / 255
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
