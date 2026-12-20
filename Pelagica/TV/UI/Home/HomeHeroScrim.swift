//
//  HomeHeroScrim.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

/// One small cached cover image instead of two live gradient layers.
struct HomeHeroScrim: View {
    var body: some View {
        Group {
            if let cover = Self.cover {
                Image(decorative: cover, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.black.opacity(0.35)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @MainActor private static let cover: CGImage? = {
        let renderer = ImageRenderer(content: HomeHeroScrimCover())
        renderer.scale = 1
        return renderer.cgImage
    }()
}
