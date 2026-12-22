//
//  PlayerScrubPreviewArea.swift
//  Pelagica
//

import SwiftUI

/// Scrub position readout above the timeline: a trickplay card with its clock, or a large clock alone.
struct PlayerScrubPreviewArea: View {
    let seconds: TimeInterval
    let trickplay: TrickplayProvider?
    let progress: CGFloat

    private static let cardClockRowHeight: CGFloat = 27

    var body: some View {
        Group {
            if let trickplay {
                let size = ScrubPreview.previewSize(
                    thumbnailWidth: trickplay.thumbnailWidth,
                    thumbnailHeight: trickplay.thumbnailHeight
                )
                let cardHeight = size.height + LayoutSpacing.compact + Self.cardClockRowHeight
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let half = ScrubPreview.cardWidth / 2
                    let knobX = max(0, min(width, width * progress))
                    let clampedX = max(half, min(width - half, knobX))
                    VStack(spacing: LayoutSpacing.compact) {
                        ScrubPreview(seconds: seconds, trickplay: trickplay)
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
            } else {
                Text(ScrubberBar.format(seconds))
                    .font(.playerScrubClockLarge)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.bottom, LayoutSpacing.regular)
            }
        }
        .transition(.opacity)
    }
}
