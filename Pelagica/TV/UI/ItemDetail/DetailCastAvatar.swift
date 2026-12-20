//
//  DetailCastAvatar.swift
//  Pelagica
//

import NukeUI
import SwiftUI

struct DetailCastAvatar: View {
    let member: DetailCastMember
    let isFocused: Bool

    private let avatarSize = LayoutMetrics.castAvatarSize

    var body: some View {
        AnyShape(.circle)
            .fill(.surfaceSubtle)
            .overlay {
                if let request = ArtworkImage.request(for: member.imageURL) {
                    LazyImage(request: request) { state in
                        if let image = state.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                } else {
                    DetailCastPlaceholder(avatarSize: avatarSize)
                }
            }
            .frame(width: avatarSize, height: avatarSize)
            .clipShape(.circle)
            .overlay {
                AnyShape(.circle)
                    .stroke(Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255), lineWidth: 5)
                    .opacity(isFocused ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(.easeInOut(duration: 0.15), value: isFocused)
            }
    }
}
