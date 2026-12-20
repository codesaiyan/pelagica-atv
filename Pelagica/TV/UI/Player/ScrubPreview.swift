//
//  ScrubPreview.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ScrubPreview: View {
    let seconds: TimeInterval
    let trickplay: TrickplayProvider?

    @State private var image: CGImage?

    private static let thumbnailWidth: CGFloat = 400

    var body: some View {
        VStack(spacing: LayoutSpacing.medium) {
            if let trickplay {
                ZStack {
                    Color.black
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable().scaledToFill()
                    }
                }
                .frame(
                    width: Self.thumbnailWidth,
                    height: Self.thumbnailWidth * CGFloat(trickplay.thumbnailHeight) / CGFloat(trickplay.thumbnailWidth)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.7), lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: DeviceCapabilities.usesSolidEffects ? 4 : 16)
            }

            Text(ScrubberBar.format(seconds))
                .font(.timecodeLarge)
                .foregroundStyle(.white)
                .padding(.horizontal, LayoutSpacing.regular)
                .padding(.vertical, LayoutSpacing.compact)
                .background(.black.opacity(0.6), in: Capsule())
        }
        .task(id: trickplay?.thumbnailIndex(at: seconds)) {
            guard let trickplay else { return }
            let loaded = await trickplay.thumbnail(at: trickplay.thumbnailIndex(at: seconds))
            if !Task.isCancelled, let loaded { image = loaded }
        }
    }
}
