//
//  PlayProgressIcon.swift
//  Pelagica
//

import SwiftUI

/// Play glyph of the play button, ringed by the resume progress when there is some.
struct PlayProgressIcon: View {
    let progress: Double?
    private let lineWidth: CGFloat = 4
    private let ringSize: CGFloat = PelagicaTheme.heroPillGlyphSize + 12

    var body: some View {
        ZStack {
            if let progress {
                AnyShape(.circle)
                    .stroke(.primary.opacity(0.25), lineWidth: lineWidth)
                AnyShape(.circle)
                    .trim(from: 0, to: progress)
                    .stroke(
                        .primary,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            Image(systemName: "play.fill")
        }
        .frame(width: ringSize, height: ringSize)
    }
}
