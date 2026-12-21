//
//  SeekReadoutView.swift
//  Pelagica
//

import SwiftUI

/// A press names its interval. A burst adds up what it has covered.
/// A hold names its rate instead of a count.
struct SeekReadoutView: View {
    let readout: SeekReadout

    var body: some View {
        Group {
            switch readout {
            case let .press(seconds, count, direction):
                HStack(spacing: LayoutSpacing.tight) {
                    Image(systemName: SkipGlyph.name(seconds: seconds, direction: direction))
                        .font(.playerReadout)
                    if count > 1 {
                        Text(verbatim: SeekReadout.burstTotal(seconds: seconds, count: count, direction: direction))
                            .font(.playerReadout)
                            .monospacedDigit()
                    }
                }
            case let .hold(rate, direction):
                HStack(spacing: LayoutSpacing.tight) {
                    Image(systemName: direction < 0 ? "chevron.left.2" : "chevron.right.2")
                        .font(.playerReadout)
                    Text(verbatim: SeekReadout.holdRateText(rate))
                        .font(.playerReadout)
                        .monospacedDigit()
                }
            }
        }
        .foregroundStyle(.white)
        .transition(.opacity)
    }
}
