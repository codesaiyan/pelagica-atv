//
//  HomeBackdropView.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

/// Loads the backdrop the way Pelagica already does: one image, no crossfade layers.
struct HomeBackdropView: View {
    @Environment(AppState.self) private var appState
    let item: BaseItemDto?

    private var request: ImageRequest? {
        HomeHeroArtwork.backdropURL(for: item, client: appState.client)
            .flatMap { ArtworkImage.request(for: $0) }
    }

    var body: some View {
        ZStack {
            Color.black
            LazyImage(request: request) { state in
                if let image = state.image {
                    image
                        .resizable()
                        .scaledToFill()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transaction { $0.disablesAnimations = true }
    }
}
