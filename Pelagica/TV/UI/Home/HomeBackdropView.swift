//
//  HomeBackdropView.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

/// Shows the hero backdrop. The hero owner loads and swaps it with the logo.
struct HomeBackdropView: View {
    let backdrop: CGImage?

    var body: some View {
        ZStack {
            Color.black
            if let backdrop {
                Image(decorative: backdrop, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .allowsHitTesting(false)
        .transaction { $0.disablesAnimations = true }
    }
}
