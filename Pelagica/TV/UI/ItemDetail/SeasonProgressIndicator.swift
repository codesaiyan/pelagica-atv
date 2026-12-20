//
//  SeasonProgressIndicator.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import NukeUI
import SwiftUI

/// Ring of the episodes watched in a season, turned into a checkmark once all
/// are watched. It takes the chip's foreground so it stays readable on a selected chip.
struct SeasonProgressIndicator: View {
    let progress: EpisodeProgress

    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 20
    private let lineWidth: CGFloat = 3

    var body: some View {
        Group {
            if progress.isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .scaledToFit()
            } else {
                ZStack {
                    AnyShape(.circle)
                        .stroke(.foreground.opacity(0.3), lineWidth: lineWidth)
                    AnyShape(.circle)
                        .trim(from: 0, to: progress.fraction)
                        .stroke(.foreground, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(lineWidth / 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
