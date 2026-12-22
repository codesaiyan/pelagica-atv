//
//  CountdownRingIcon.swift
//  Pelagica
//

import SwiftUI

/// The autoplay countdown: a depleting arc around `play.fill`.
///
/// Only the arc, no track behind it. The countdown publishes one tick per second, so the
/// trim animates linearly across each second to drain smoothly instead of stepping.
struct CountdownRingIcon: View {
    /// 1...0, or nil when no countdown is running so the glyph stands alone.
    let progress: Double?
    let diameter: CGFloat
    var color: Color = .white

    private var hasRing: Bool { progress != nil }
    private var lineWidth: CGFloat { max(2, (diameter * 0.09).rounded()) }
    /// SF Symbols centers `play.fill` on its layout box, while the triangle carries its mass
    /// at the base. This nudges the glyph onto the ring's optical centre.
    private var glyphNudge: CGFloat { hasRing ? diameter * 0.025 : 0 }
    private var restingGlyphSize: CGFloat { (0.85 * diameter).rounded() }
    private var ringedGlyphSize: CGFloat { (0.5 * diameter).rounded() }
    private var glyphScale: CGFloat { hasRing ? ringedGlyphSize / restingGlyphSize : 1 }

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: progress ?? 1)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .scaleEffect(hasRing ? 1 : 1.12)
                .opacity(hasRing ? 1 : 0)
                .animation(.linear(duration: 1), value: progress)

            Image(systemName: "play.fill")
                .font(.icon(size: restingGlyphSize))
                .scaleEffect(glyphScale)
                .offset(x: glyphNudge)
                .foregroundStyle(color)
        }
        .frame(width: diameter, height: diameter)
        .animation(.smooth(duration: 0.32), value: hasRing)
    }
}
