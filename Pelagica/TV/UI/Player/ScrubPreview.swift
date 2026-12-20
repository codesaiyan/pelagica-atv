//
//  ScrubPreview.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Trickplay thumbnail shown above the timeline while scrubbing, in the tvOS system player style.
struct ScrubPreview: View {
    let seconds: TimeInterval
    let trickplay: TrickplayProvider?

    @State private var image: CGImage?

    private static let previewHeight: CGFloat = 200
    private static let maxWidth: CGFloat = 420

    var body: some View {
        Group {
            if let trickplay {
                let size = Self.previewSize(
                    thumbnailWidth: trickplay.thumbnailWidth,
                    thumbnailHeight: trickplay.thumbnailHeight
                )
                ZStack {
                    Color.black
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable().scaledToFill()
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: LayoutMetrics.overlayCornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LayoutMetrics.overlayCornerRadius, style: .continuous)
                        .stroke(.strokeSubtle, lineWidth: 1)
                }
                .shadow(color: .black.opacity(DeviceCapabilities.usesSolidEffects ? 0.2 : 0.45), radius: 12, y: 6)
            }
        }
        .task(id: trickplay?.thumbnailIndex(at: seconds)) {
            guard let trickplay else { return }
            let loaded = await trickplay.thumbnail(at: trickplay.thumbnailIndex(at: seconds))
            if !Task.isCancelled, let loaded { image = loaded }
        }
    }

    static func previewSize(thumbnailWidth: Int, thumbnailHeight: Int) -> CGSize {
        let aspect = thumbnailHeight > 0
            ? CGFloat(thumbnailWidth) / CGFloat(thumbnailHeight)
            : 16 / 9
        let width = min(previewHeight * aspect, maxWidth)
        return CGSize(width: width, height: width / aspect)
    }
}
