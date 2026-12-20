//
//  ProfileImageView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct ProfileImageView: View {
    let url: URL?

    var body: some View {
        LazyImage(request: ArtworkImage.request(for: url)) { state in
            if let image = state.image {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.white.opacity(0.3))
                    .background(Color.white.opacity(0.06))
            }
        }
        .clipShape(.circle)
        .overlay {
            AnyShape(.circle).stroke(Color.white.opacity(0.1), lineWidth: 1)
        }
    }
}
