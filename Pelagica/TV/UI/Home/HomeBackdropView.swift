//
//  HomeBackdropView.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

/// Shows the hero backdrop. The hero owner loads and swaps it with the logo.
struct HomeBackdropView: View {
    let backdrop: CGImage?
    var isLoading = false

    var body: some View {
        ZStack {
            Color.black
            if let backdrop {
                Image(decorative: backdrop, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .transaction { $0.disablesAnimations = true }
            } else if isLoading {
                SkeletonView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .allowsHitTesting(false)
    }
}
