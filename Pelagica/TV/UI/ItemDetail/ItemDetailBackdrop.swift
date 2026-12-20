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

struct HeroBackdrop {
    var resource: CGImage?
    var colors: [Color] = []
}

struct DetailHeroBackdropView<Key: Equatable>: View {
    let key: Key
    let load: () async -> HeroBackdrop

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var layers: [Layer] = []
    @State private var nextLayerID = 0
    @State private var fullAspectRatio: CGFloat = 16 / 9

    private let settleDelay: Duration = .milliseconds(100)
    private let fadeDuration: TimeInterval = 0.5

    var body: some View {
        GeometryReader { proxy in
            let screenSize = CGSize(
                width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            )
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
        }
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

/// Blending the backdrop's gradients, artwork, overlay and masks live on every
/// frame dropped frames on an Apple TV 4K.
@MainActor
enum HeroBackdropRenderer {
    /// Share of the screen the artwork takes, from the top trailing corner.
    static let artworkShare: CGFloat = 0.66
    private static let artworkDimming: CGFloat = 0.2
    /// The glows and fades are smooth enough to be drawn small and stretched over the screen.
    private static let coverWidth: CGFloat = 480

    /// Everything drawn over the artwork as one full-screen image: the corner glows,
    /// with a soft hole over the artwork that carries its fades and its dimming.
    static func cover(
        glowColors: [Color]?,
        background: Color,
        aspectRatio: CGFloat,
        isRightToLeft: Bool
    ) async -> CGImage? {
        let size = CGSize(width: coverWidth, height: (coverWidth / max(aspectRatio, 0.1)).rounded())
        let renderer = ImageRenderer(content: HeroBackdropCoverView(
            glowColors: glowColors,
            background: background,
            artworkShare: artworkShare,
            artworkDimming: artworkDimming,
            isRightToLeft: isRightToLeft
        )
        .frame(width: size.width, height: size.height))
        renderer.scale = 1
        renderer.isOpaque = false
        return renderer.cgImage
    }
}

private struct HeroBackdropCoverView: View {
    let glowColors: [Color]?
    let background: Color
    let artworkShare: CGFloat
    let artworkDimming: CGFloat
    let isRightToLeft: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                background
                if let glowColors {
                    ForEach(Array(glowColors.enumerated()), id: \.offset) { index, color in
                        RadialGradient(
                            colors: [color, color.opacity(0)],
                            center: Self.corner(at: index),
                            startRadius: 0,
                            endRadius: max(proxy.size.width, proxy.size.height) * 0.75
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

/// Opaque where the artwork is fully visible, fading out towards its leading and bottom edges.
private struct HeroBackdropVisibilityView: View {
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

/// The page backdrop for a Jellyfin item, loaded through Nuke.
struct MediaHeroBackgroundView: View {
    let item: BaseItemDto
    let client: JellyfinClient?

    var body: some View {
        DetailHeroBackdropView(key: key, load: loadBackdrop)
    }

    private var backdropURL: URL? {
        DetailArtwork.backdropURL(for: item, client: client)
    }

    private var key: String {
        "\(item.id ?? "")-\(backdropURL?.absoluteString ?? "none")"
    }

    private func loadBackdrop() async -> HeroBackdrop {
        guard let url = backdropURL,
              let request = ArtworkImage.request(for: url),
              let image = try? await ImagePipeline.shared.image(for: request),
              let cgImage = image.cgImage,
              !Task.isCancelled else {
            return HeroBackdrop()
        }
        let corners = await ArtworkCorners.colors(of: cgImage)
        return HeroBackdrop(
            resource: cgImage,
            colors: corners.count == 4 ? corners : []
        )
    }
}
