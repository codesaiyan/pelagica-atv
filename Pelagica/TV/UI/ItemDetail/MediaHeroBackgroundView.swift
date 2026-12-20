//
//  MediaHeroBackgroundView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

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
