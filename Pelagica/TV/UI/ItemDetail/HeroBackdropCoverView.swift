//
//  HeroBackdropCoverView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct HeroBackdropCoverView: View {
    let glowColors: [Color]?
    let background: Color
    let artworkShare: CGFloat
    let artworkDimming: CGFloat
    let isRightToLeft: Bool
    let size: CGSize

    var body: some View {
        ZStack {
            background
            if let glowColors {
                ForEach(Array(glowColors.enumerated()), id: \.offset) { index, color in
                    RadialGradient(
                        colors: [color, color.opacity(0)],
                        center: Self.corner(at: index),
                        startRadius: 0,
                        endRadius: max(size.width, size.height) * 0.75
                    )
                }
            }
            HeroBackdropVisibilityView(share: artworkShare, isRightToLeft: isRightToLeft)
                .blendMode(.destinationOut)
            HeroBackdropVisibilityView(share: artworkShare, isRightToLeft: isRightToLeft)
                .opacity(artworkDimming)
                .blendMode(.plusLighter)
        }
        .compositingGroup()
    }

    private static func corner(at index: Int) -> UnitPoint {
        switch index {
        case 0: .topLeading
        case 1: .topTrailing
        case 2: .bottomTrailing
        default: .bottomLeading
        }
    }
}
