//
//  PlayerControlsTopBar.swift
//  Pelagica
//

import SwiftUI

/// Title on the left and device clock on the right, above the picture.
struct PlayerControlsTopBar: View {
    let title: String
    let subtitle: String?
    let visible: Bool

    var body: some View {
        VStack(spacing: LayoutSpacing.none) {
            HStack(alignment: .top) {
                PlayerControlsHeaderView(title: title, subtitle: subtitle)
                    .opacity(visible ? 1 : 0)
                Spacer(minLength: 0)
                PlayerClockText()
                    .opacity(visible ? 1 : 0)
            }
            .padding(.horizontal, LayoutSpacing.screenEdge)
            .padding(.top, LayoutSpacing.page)
            Spacer(minLength: 0)
        }
        .animation(.easeInOut(duration: 0.25), value: visible)
        .allowsHitTesting(false)
    }
}
