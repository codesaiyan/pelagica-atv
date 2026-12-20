//
//  CardProgressBar.swift
//  Pelagica
//

import SwiftUI

struct CardProgressBar: View {
    let progress: Double

    var body: some View {
        Capsule(style: .continuous)
            .fill(.progressTrack)
            .frame(height: 4)
            .overlay(alignment: .leading) {
                Canvas { context, size in
                    let width = size.width * min(max(progress, 0), 1)
                    context.fill(
                        Capsule(style: .continuous).path(
                            in: CGRect(x: 0, y: 0, width: width, height: size.height)
                        ),
                        with: .color(.progressFill)
                    )
                }
            }
            .accessibilityElement()
            .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}
