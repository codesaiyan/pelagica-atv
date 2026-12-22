//
//  PlayerScrubPreviewArea.swift
//  Pelagica
//

import AetherEngine
import SwiftUI

/// Scrub position readout above the timeline: a preview card with its clock, or a large clock alone.
struct PlayerScrubPreviewArea: View {
    let seconds: TimeInterval
    let preview: ScrubPreviewProvider
    let progress: CGFloat

    var body: some View {
        Group {
            if let image = preview.previewImage {
                PlayerScrubPreviewCard(
                    seconds: seconds,
                    imageHeight: ScrubPreview.previewImageHeight(for: image),
                    progress: progress
                ) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                }
            } else if preview.showsPreviewView, let view = preview.previewView {
                PlayerScrubPreviewCard(
                    seconds: seconds,
                    imageHeight: ScrubPreview.cardWidth * 9 / 16,
                    progress: progress
                ) {
                    ScrubPreviewViewHost(view: view)
                }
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
