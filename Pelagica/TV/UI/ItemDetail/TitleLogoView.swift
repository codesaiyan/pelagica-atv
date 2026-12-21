//
//  TitleLogoView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

/// The title's logo when the server has one, its name otherwise. The name stays
/// until the logo is decoded, so a slow or broken logo never leaves an empty title.
struct TitleLogoView: View {
    let title: String
    let logoURL: URL?
    let maxSize: CGSize
    var alignment: Alignment = .bottomLeading
    /// Sizes the view to the logo itself rather than to `maxSize`, so a wide,
    /// short logo leaves no empty band.
    var hugsLogo = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loaded: (key: String, image: Image)?
    @State private var failedKey: String?

    var body: some View {
        ZStack(alignment: alignment) {
            if let image = currentImage {
                logo(image)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                    .transition(.opacity)
            } else if let cacheKey, failedKey != cacheKey {
                // Do not flash the plain title while a known logo is loading.
                Color.clear
                    .frame(width: maxSize.width, height: maxSize.height)
            } else {
                Text(title)
                    .font(.heroTitle)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(textAlignment)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: alignment)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isHeader)
        .task(id: cacheKey) { await load() }
    }

    @ViewBuilder
    private func logo(_ image: Image) -> some View {
        let fitted = image.resizable().scaledToFit()
        if hugsLogo {
            FittedLogoLayout(maxSize: maxSize) { fitted }
        } else {
            fitted.frame(maxWidth: maxSize.width, maxHeight: maxSize.height, alignment: alignment)
        }
    }

    private var cacheKey: String? {
        guard let logoURL else { return nil }
        return "\(logoURL.absoluteString)|\(Int(maxSize.width))x\(Int(maxSize.height))"
    }

    private var currentImage: Image? {
        guard let cacheKey else { return nil }
        if let loaded, loaded.key == cacheKey {
            return loaded.image
        }
        if let logoURL, let request = ArtworkImage.request(for: logoURL),
           let container = ImagePipeline.shared.cache[request],
           let cgImage = container.image.cgImage {
            return Image(decorative: cgImage, scale: 1)
        }
        return Self.cache[cacheKey]
    }

    private var textAlignment: TextAlignment {
        switch alignment.horizontal {
        case .center: .center
        case .trailing: .trailing
        default: .leading
        }
    }

    private func load() async {
        guard let cacheKey, let logoURL else { return }
        if currentImage != nil {
            failedKey = nil
            return
        }
        guard let request = ArtworkImage.request(for: logoURL) else {
            failedKey = cacheKey
            return
        }
        do {
            let platformImage = try await ImagePipeline.shared.image(for: request)
            guard !Task.isCancelled, let cgImage = platformImage.cgImage else { return }
            let image = Image(decorative: cgImage, scale: 1)
            if Self.cache.count >= 64 {
                Self.cache.removeAll()
            }
            Self.cache[cacheKey] = image
            failedKey = nil
            withAnimation(reduceMotion ? nil : Motion.crossfade) {
                loaded = (cacheKey, image)
            }
        } catch {
            guard !Task.isCancelled else { return }
            failedKey = cacheKey
        }
    }

    @MainActor private static var cache: [String: Image] = [:]
}
