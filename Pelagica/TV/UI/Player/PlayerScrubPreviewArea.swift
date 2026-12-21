//
//  PlayerScrubPreviewArea.swift
//  Pelagica
//

import SwiftUI

/// Scrub position readout above the timeline: a trickplay card with its clock, or a large clock alone.
struct PlayerScrubPreviewArea: View {
    let seconds: TimeInterval
    let trickplay: TrickplayProvider?

    var body: some View {
        Group {
            if trickplay != nil {
                VStack(spacing: LayoutSpacing.compact) {
                    ScrubPreview(seconds: seconds, trickplay: trickplay)
                    Text(ScrubberBar.format(seconds))
                        .font(.playerScrubClockCard)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            } else {
                Text(ScrubberBar.format(seconds))
                    .font(.playerScrubClockLarge)
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
        .transition(.opacity)
    }
}
