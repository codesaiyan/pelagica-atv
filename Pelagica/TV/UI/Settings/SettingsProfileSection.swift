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
            ProfileImageView(url: userProfileImageUrl)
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
                appState.signOut()
            } label: {
                Text(Strings.Sidebar.logout)
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
            .frame(maxWidth: 250)
        }
    }

    private var userProfileImageUrl: URL? {
        guard let id = appState.currentUser?.id,
            let tag = appState.currentUser?.primaryImageTag,
            let client = appState.client
        else { return nil }
        let request = Paths.getUserImage(parameters: Paths.GetUserImageParameters(
            userID: id,
            tag: tag
        ))
        return client.url(with: request, queryAPIKey: true)
    }
}
