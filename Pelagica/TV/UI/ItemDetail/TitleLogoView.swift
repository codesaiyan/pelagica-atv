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

    var body: some View {
        ZStack(alignment: alignment) {
            if let image = currentImage {
                logo(image)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                    .transition(.opacity)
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
        guard let cacheKey, let logoURL, currentImage == nil,
              let request = ArtworkImage.request(for: logoURL),
              let platformImage = try? await ImagePipeline.shared.image(for: request),
              let cgImage = platformImage.cgImage,
              !Task.isCancelled else { return }
        let image = Image(decorative: cgImage, scale: 1)
        if Self.cache.count >= 64 {
            Self.cache.removeAll()
        }
        Self.cache[cacheKey] = image
        withAnimation(reduceMotion ? nil : Motion.crossfade) {
            loaded = (cacheKey, image)
        }
    }

    @MainActor private static var cache: [String: Image] = [:]
}

/// Offers the logo its whole box and takes only the size it fits to.
private struct FittedLogoLayout: Layout {
    let maxSize: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(fittingProposal(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: fittingProposal(proposal))
    }

    private func fittingProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: min(proposal.width ?? maxSize.width, maxSize.width), height: maxSize.height)
    }
}
