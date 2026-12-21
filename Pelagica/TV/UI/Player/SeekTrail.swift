//
//  SeekTrail.swift
//  Pelagica
//

import SwiftUI

/// What the seek gesture has covered, as one continuous sweep from where it started to the knob.
struct SeekTrail: View {
    let readout: SeekReadout?
    let originX: CGFloat
    let knobX: CGFloat
    let trackHeight: CGFloat

    var body: some View {
        if let opacity {
            Capsule()
                .fill(.white.opacity(opacity))
                .frame(width: abs(knobX - originX), height: trackHeight)
                .offset(x: min(originX, knobX))
        }
    }

    private var opacity: Double? {
        Self.opacity(for: readout)
    }

    /// Press draws 0.3. A hold grows from 0.15 to 0.5 with its stage.
    nonisolated static func opacity(for readout: SeekReadout?) -> Double? {
        switch readout {
        case .press: return 0.3
        case .hold(let rate, _): return 0.15 + 0.35 * SeekReadout.holdStageFraction(rate)
        case nil: return nil
        }
    }
}
