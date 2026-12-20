//
//  ScrollHintChevron.swift
//  Pelagica
//
//  Fold marker for tvOS detail pages: a floating chevron centered under the action row.
//

import SwiftUI

/// White rather than accent-tinted: several accents sit between 2.1:1 and 2.9:1 against the
/// dark scrim, unreadable for a thin glyph at couch distance. White's weak case is a bright
/// backdrop, which the scrim plus the shadow covers.
struct ScrollHintChevron: View {
    let isVisible: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted = false

    var body: some View {
        Image(systemName: "chevron.compact.down")
            .font(.scrollHint)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 6)
            .offset(y: lifted ? LayoutSpacing.compact : -LayoutSpacing.compact)
            .opacity(isVisible ? 1 : 0)
            .animation(.easeInOut(duration: 0.25), value: isVisible)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Drive the float off visibility, not onAppear: a repeatForever animation left running
            // behind a hidden view keeps the display link awake on every detail page.
            .onChange(of: isVisible, initial: true) { _, visible in
                guard !reduceMotion else {
                    lifted = false
                    return
                }
                if visible {
                    withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                        lifted = true
                    }
                } else {
                    withAnimation(.linear(duration: 0)) { lifted = false }
                }
            }
    }
}
