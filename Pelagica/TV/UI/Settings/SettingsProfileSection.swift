//
//  SettingsProfileSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct SettingsProfileSection: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(spacing: LayoutSpacing.regular) {
            ProfileImageView(url: ProfileArtwork.userImageURL(user: appState.currentUser, client: appState.client))
                .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                Text(appState.currentUser?.name ?? Strings.Sidebar.unknownUser)
                    .foregroundStyle(.white)
                    .font(.screenHeading)
                    .lineLimit(1)

                Text(
                    (appState.serverName ?? Strings.Player.unknown) + " ⋅ " +
                        (appState.client?.configuration.url.absoluteString ?? Strings.Player.unknown)
                )
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                appState.switchProfile()
            } label: {
                Text(Strings.Profiles.switchProfile)
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
            .frame(maxWidth: 320)

            Button {
                Task { await appState.signOut() }
            } label: {
                Text(Strings.Sidebar.logout)
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
            .frame(maxWidth: 250)
        }
    }

}
