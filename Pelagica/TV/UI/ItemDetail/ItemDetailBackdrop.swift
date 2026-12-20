//
//  ItemDetailBackdrop.swift
//  Pelagica
//
//  The detail page hero backdrop: artwork fills the top
//  trailing 66% of the screen, corner glows come from the artwork's own colours,
//  and a faded cover lets the artwork sit under the hero text.
//

import JellyfinAPI
import Nuke
import SwiftUI

struct DetailHeroBackdropView<Key: Equatable>: View {
    let key: Key
    let load: () async -> HeroBackdrop

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var layers: [Layer] = []
    @State private var nextLayerID = 0
    @State private var fullAspectRatio: CGFloat = 16 / 9
    @State private var screenSize: CGSize = .zero

    private let settleDelay: Duration = .milliseconds(100)
    private let fadeDuration: TimeInterval = 0.5

    var body: some View {
        ZStack {
                Color.black
                    .ignoresSafeArea()
                    .onGeometryChange(for: CGFloat.self) {
                        ($0.size.width / max($0.size.height, 1) * 100).rounded() / 100
                    } action: {
                        fullAspectRatio = $0
                    }

                ForEach(layers) { layer in
                    layerView(layer, screenSize: screenSize)
                        .compositingGroup()
                        .transition(.opacity)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
        .task(id: key) {
            await update()
        }
    }

    private func layerView(_ layer: Layer, screenSize: CGSize) -> some View {
        ZStack {
            Group {
                if let artwork = layer.artwork {
                    Image(decorative: artwork, scale: 1)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.surfaceSubtle
                }
            }
            .frame(
                width: screenSize.width * HeroBackdropRenderer.artworkShare,
                height: screenSize.height * HeroBackdropRenderer.artworkShare
            )
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .ignoresSafeArea()

            if let cover = layer.cover {
                Image(decorative: cover, scale: 1)
                    .resizable()
                    .ignoresSafeArea()
            }
        }
        .accessibilityHidden(true)
    }

    /// The new backdrop is only committed once its artwork and colours are ready,
    /// then fades in over the previous one.
    private func update() async {
        if !layers.isEmpty {
            try? await Task.sleep(for: settleDelay)
            guard !Task.isCancelled else { return }
        }

        let backdrop = await load()
        guard !Task.isCancelled else { return }

        let layer = await render(backdrop)
        guard !Task.isCancelled else { return }
        nextLayerID += 1
        withAnimation(.easeInOut(duration: fadeDuration)) {
            layers.append(layer)
        }

        try? await Task.sleep(for: .seconds(fadeDuration))
        guard !Task.isCancelled else { return }
        layers.removeAll { $0.id != layer.id }
    }

    private func render(_ backdrop: HeroBackdrop) async -> Layer {
        let cover = await HeroBackdropRenderer.cover(
            glowColors: backdrop.colors.count == 4 ? backdrop.colors : nil,
            background: .black,
            aspectRatio: fullAspectRatio,
            isRightToLeft: layoutDirection == .rightToLeft
        )
        return Layer(id: nextLayerID, artwork: backdrop.resource, cover: cover)
    }

    private struct Layer: Identifiable {
        let id: Int
        let artwork: CGImage?
        let cover: CGImage?
    }
}
