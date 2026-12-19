//
//  ItemDetailBackdrop.swift
//  Pelagica
//
//  The hero backdrop from Strimr's tvOS detail page: artwork fills the top
//  trailing 66% of the screen, corner glows come from the artwork's own colours,
//  and a faded cover lets the artwork sit under the hero text.
//

import JellyfinAPI
import Nuke
import SwiftUI
import UIKit

struct HeroBackdrop {
    var resource: UIImage?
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
                    Image(uiImage: artwork)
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

            Image(uiImage: layer.cover)
                .resizable()
                .ignoresSafeArea()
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
        async let cover = HeroBackdropRenderer.cover(
            glowColors: backdrop.colors.count == 4 ? backdrop.colors.map { UIColor($0) } : nil,
            background: UIColor.black,
            aspectRatio: fullAspectRatio,
            isRightToLeft: layoutDirection == .rightToLeft
        )
        let artwork = backdrop.resource
        return await Layer(id: nextLayerID, artwork: artwork, cover: cover)
    }

    private struct Layer: Identifiable {
        let id: Int
        let artwork: UIImage?
        let cover: UIImage
    }
}

/// Blending the backdrop's gradients, artwork, overlay and masks live on every
/// frame dropped frames on an Apple TV 4K.
nonisolated enum HeroBackdropRenderer {
    /// Share of the screen the artwork takes, from the top trailing corner.
    static let artworkShare: CGFloat = 0.66
    private static let artworkDimming: CGFloat = 0.2
    /// The glows and fades are smooth enough to be drawn small and stretched over the screen.
    private static let coverWidth: CGFloat = 480

    /// Everything drawn over the artwork as one full-screen image: the corner glows,
    /// with a soft hole over the artwork that carries its fades and its dimming.
    @concurrent
    static func cover(
        glowColors: [UIColor]?,
        background: UIColor,
        aspectRatio: CGFloat,
        isRightToLeft: Bool
    ) async -> UIImage {
        let size = CGSize(width: coverWidth, height: (coverWidth / max(aspectRatio, 0.1)).rounded())
        let rect = CGRect(origin: .zero, size: size)
        let visibility = artworkVisibility(size: size, isRightToLeft: isRightToLeft)
        return UIGraphicsImageRenderer(size: size, format: format(opaque: false)).image { context in
            background.setFill()
            context.fill(rect)
            if let glowColors {
                drawGlows(glowColors, in: context.cgContext, size: size)
            }
            visibility.draw(in: rect, blendMode: .destinationOut, alpha: 1)
            visibility.draw(in: rect, blendMode: .plusLighter, alpha: artworkDimming)
        }
    }

    /// Black where the artwork is fully visible, fading out towards its leading and bottom edges.
    private static func artworkVisibility(size: CGSize, isRightToLeft: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: size, format: format(opaque: false)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let cgContext = context.cgContext
            cgContext.setBlendMode(.destinationIn)
            fade(in: cgContext, from: .zero, to: CGPoint(x: 0, y: size.height * artworkShare))
            let trailing = CGPoint(x: isRightToLeft ? 0 : size.width, y: 0)
            let leading = CGPoint(
                x: isRightToLeft ? size.width * artworkShare : size.width * (1 - artworkShare),
                y: 0
            )
            fade(in: cgContext, from: trailing, to: leading)
        }
    }

    private static func format(opaque: Bool) -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        format.preferredRange = .standard
        return format
    }

    private static func drawGlows(_ colors: [UIColor], in context: CGContext, size: CGSize) {
        let corners = [
            CGPoint.zero,
            CGPoint(x: size.width, y: 0),
            CGPoint(x: size.width, y: size.height),
            CGPoint(x: 0, y: size.height),
        ]
        let radius = max(size.width, size.height) * 0.75
        for (color, corner) in zip(colors, corners) {
            let stops = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
            guard let glow = CGGradient(colorsSpace: nil, colors: stops, locations: [0, 1]) else { continue }
            context.drawRadialGradient(
                glow,
                startCenter: corner,
                startRadius: 0,
                endCenter: corner,
                endRadius: radius,
                options: []
            )
        }
    }

    private static func fade(in context: CGContext, from start: CGPoint, to end: CGPoint) {
        let stops = [
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
        ] as CFArray
        guard let gradient = CGGradient(colorsSpace: nil, colors: stops, locations: [0, 0.25, 1]) else { return }
        context.drawLinearGradient(
            gradient,
            start: start,
            end: end,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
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
              !Task.isCancelled else {
            return HeroBackdrop()
        }
        let corners = await (try? ArtworkCorners.colors(of: image)) ?? []
        return HeroBackdrop(
            resource: image,
            colors: corners.count == 4 ? corners.map { Color(uiColor: $0) } : []
        )
    }
}
