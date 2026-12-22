//
//  PlayerScrubPreviewCard.swift
//  Pelagica
//

import SwiftUI

/// Preview picture with the scrub clock below, clamped inside the timeline width.
struct PlayerScrubPreviewCard<Picture: View>: View {
    let seconds: TimeInterval
    let imageHeight: CGFloat
    let progress: CGFloat
    let picture: Picture

    private static var cardClockRowHeight: CGFloat { 27 }

    init(
        seconds: TimeInterval,
        imageHeight: CGFloat,
        progress: CGFloat,
        @ViewBuilder picture: () -> Picture
    ) {
        self.seconds = seconds
        self.imageHeight = imageHeight
        self.progress = progress
        self.picture = picture()
    }

    var body: some View {
        let cardHeight = imageHeight + LayoutSpacing.compact + Self.cardClockRowHeight
        GeometryReader { proxy in
            let width = proxy.size.width
            let half = ScrubPreview.cardWidth / 2
            let knobX = max(0, min(width, width * progress))
            let clampedX = max(half, min(width - half, knobX))
            VStack(spacing: LayoutSpacing.compact) {
                picture
                    .frame(width: ScrubPreview.cardWidth, height: imageHeight)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
                Text(ScrubberBar.format(seconds))
                    .font(.playerScrubClockCard)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(height: Self.cardClockRowHeight)
            }
            .position(x: clampedX, y: cardHeight / 2)
        }
        .frame(height: cardHeight)
        .padding(.bottom, LayoutSpacing.medium)
    }
}
