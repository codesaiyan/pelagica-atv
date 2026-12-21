//
//  HomeBackdropView.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import SwiftUI

/// Loads the backdrop the way Pelagica already does: one image, no crossfade layers.
struct HomeBackdropView: View {
    @Environment(AppState.self) private var appState
    let item: BaseItemDto?

    @State private var loaded: (key: String, image: Image)?

    private var request: ImageRequest? {
        HomeHeroArtwork.backdropURL(for: item, client: appState.client)
            .flatMap { ArtworkImage.request(for: $0) }
    }

    private var cacheKey: String? {
        request?.url?.absoluteString
    }

    private var currentImage: Image? {
        guard let cacheKey else { return nil }
        if let loaded, loaded.key == cacheKey {
            return loaded.image
        }
        if let request, let container = ImagePipeline.shared.cache[request],
           let cgImage = container.image.cgImage {
            return Image(decorative: cgImage, scale: 1)
        }
        return nil
    }

    var body: some View {
        ZStack {
            Color.black
            if let image = currentImage {
                image
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .allowsHitTesting(false)
        .transaction { $0.disablesAnimations = true }
        .task(id: cacheKey) {
            await load()
        }
    }

    private func load() async {
        guard let cacheKey, currentImage == nil, let request else { return }
        guard let platformImage = try? await ImagePipeline.shared.image(for: request),
              let cgImage = platformImage.cgImage,
              !Task.isCancelled else { return }
        loaded = (cacheKey, Image(decorative: cgImage, scale: 1))
    }
}
