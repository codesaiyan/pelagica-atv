//
//  HeroBackdropVisibilityView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

/// Opaque where the artwork is fully visible, fading out towards its leading and bottom edges.
struct HeroBackdropVisibilityView: View {
    let share: CGFloat
    let isRightToLeft: Bool

    var body: some View {
        let stops: [Gradient.Stop] = [
            .init(color: .black, location: 0),
            .init(color: .black, location: share * 0.25),
            .init(color: .black.opacity(0), location: share),
            .init(color: .black.opacity(0), location: 1)
        ]
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .mask {
                LinearGradient(
                    stops: stops,
                    startPoint: isRightToLeft ? .leading : .trailing,
                    endPoint: isRightToLeft ? .trailing : .leading
                )
            }
    }
}
