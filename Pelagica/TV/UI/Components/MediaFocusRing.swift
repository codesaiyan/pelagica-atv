//
//  MediaFocusRing.swift
//  Pelagica
//

import SwiftUI

/// The white ring around focused artwork: a 3 pt stroke sitting outside the picture. It is drawn
/// outward, so it never covers the image.
///
/// Draw it on the clipped artwork itself, not on the button that carries it. tvOS still draws its
/// own plate around a focused button, and a plate plus a ring reads as one very thick halo.
struct MediaFocusRing: View {
    let cornerRadius: CGFloat
    let isFocused: Bool

    /// How far outside the content the ring sits. Also the stroke width, since `strokeBorder`
    /// draws inward from the padded path, so the inner edge lands on the content's own edge.
    /// A plain line, with no glow behind it, so it is set by eye rather than copied.
    static let outset: CGFloat = 5

    /// Sodalite's light accent, not pure white: pure white reads as a hard line on artwork.
    private static let colour = Color(red: 0.898, green: 0.898, blue: 0.918)

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius + Self.outset)
            .strokeBorder(Self.colour, lineWidth: Self.outset)
            .padding(-Self.outset)
            .opacity(isFocused ? 1 : 0)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Removes tvOS's own focus plate, which is the wide halo that spreads past the card. The
    /// ring from `MediaFocusRing` is the only focus mark, so the card must not lift or cast a
    /// shadow of its own either.
    func cardLift(isFocused: Bool) -> some View {
        self.focusEffectDisabled()
    }
}
