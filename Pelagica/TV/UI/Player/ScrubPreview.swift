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

    static let cardWidth: CGFloat = 320
    private static let cornerRadius: CGFloat = 10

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
                .clipShape(.rect(cornerRadius: Self.cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
            }
        }
        .task(id: trickplay?.thumbnailIndex(at: seconds)) {
            guard let trickplay else { return }
            let loaded = await trickplay.thumbnail(at: trickplay.thumbnailIndex(at: seconds))
            if !Task.isCancelled, let loaded { image = loaded }
        }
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
