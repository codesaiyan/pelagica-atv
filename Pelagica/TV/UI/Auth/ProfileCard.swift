//
//  ProfileCard.swift
//  Pelagica
//

import IdentifiedCollections
import NukeUI
import SwiftUI

struct ProfileCard: View {
    let profile: Profile
    let imageURL: URL?
    let isLoading: Bool
    let onSelect: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            Button(action: onSelect) {
                ProfileAvatar(url: imageURL)
                    .frame(width: 200, height: 200)
                    .overlay {
                        if isLoading {
                            ProgressView()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.black.opacity(0.5), in: .circle)
                        }
                    }
            }
            .buttonStyle(PelagicaCircleButtonStyle(diameter: 200))
            .contextMenu {
                Button(Strings.Profiles.removeProfile, role: .destructive, action: onRemove)
            }

            VStack(spacing: LayoutSpacing.tight) {
                Text(profile.userName)
                    .font(.heading)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(profile.serverName)
                    .font(.bodySmall)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 240)
        }
    }
}
