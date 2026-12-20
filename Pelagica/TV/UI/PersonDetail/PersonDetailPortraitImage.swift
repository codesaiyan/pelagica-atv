//
//  PersonDetailPortraitImage.swift
//  Pelagica
//

import NukeUI
import SwiftUI

struct PersonDetailPortraitImage: View {
    let model: PersonDetailModel

    var body: some View {
        ZStack {
            Color.white.opacity(0.06)

            LazyImage(request: ArtworkImage.request(for: model.portraitURL(width: 640, height: 960))) { state in
                ZStack {
                    SkeletonView()
                        .opacity(state.image == nil && state.error == nil && !model.hasNoPortrait ? 1 : 0)
                    Image(systemName: "person")
                        .font(.system(size: 64))
                        .foregroundStyle(.white.opacity(0.3))
                        .opacity(state.error != nil || model.hasNoPortrait ? 1 : 0)
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    }
                }
            }
        }
        .frame(width: 320, height: 480)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        )
        .shadow(
            color: .black.opacity(0.85),
            radius: DeviceCapabilities.usesSolidEffects ? 12 : 40,
            y: DeviceCapabilities.usesSolidEffects ? 8 : 25
        )
    }
}
