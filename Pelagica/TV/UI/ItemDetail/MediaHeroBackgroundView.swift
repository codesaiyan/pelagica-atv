//
//  MediaHeroBackgroundView.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

/// The summary sheet backdrop: artwork in the top trailing share of the screen,
/// with corner glows drawn from its own colours.
struct MediaHeroBackgroundView: View {
    let backdrop: CGImage?
    let colors: [Color]

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var cover: CGImage?
    @State private var fullAspectRatio: CGFloat = 16 / 9
    @State private var screenSize: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black
            if let backdrop {
                Image(decorative: backdrop, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: screenSize.width * HeroBackdropRenderer.artworkShare,
                        height: screenSize.height * HeroBackdropRenderer.artworkShare
                    )
                    .clipped()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if let cover {
                Image(decorative: cover, scale: 1)
                    .resizable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
        .onGeometryChange(for: CGFloat.self) {
            ($0.size.width / max($0.size.height, 1) * 100).rounded() / 100
        } action: {
            fullAspectRatio = $0
        }
        .task(id: coverKey) {
            cover = await HeroBackdropRenderer.cover(
                glowColors: colors.count == 4 ? colors : nil,
                background: .black,
                aspectRatio: fullAspectRatio,
                isRightToLeft: layoutDirection == .rightToLeft
            )
        }
    }

    private var coverKey: CoverKey {
        CoverKey(
            colors: colors,
            aspectRatio: fullAspectRatio,
            isRightToLeft: layoutDirection == .rightToLeft
        )
    }

    private struct CoverKey: Equatable {
        let colors: [Color]
        let aspectRatio: CGFloat
        let isRightToLeft: Bool
    }
}
