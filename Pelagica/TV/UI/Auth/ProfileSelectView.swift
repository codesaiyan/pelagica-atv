//
//  ProfileSelectView.swift
//  Pelagica
//

import IdentifiedCollections
import NukeUI
import SwiftUI

struct ProfileSelectView: View {
    @Environment(AppState.self) private var appState

    @State private var signingInID: UUID?
    @State private var errorMessage: String?

    var body: some View {
        PelagicaScreen {
            PelagicaHeader()

            Text(Strings.Profiles.whoIsWatching)
                .font(.screenHeadingSemibold)
                .foregroundStyle(.white)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: LayoutSpacing.xxLarge) {
                    ForEach(appState.profiles) { profile in
                        ProfileCard(
                            profile: profile,
                            imageURL: appState.profileImageURL(for: profile),
                            isLoading: signingInID == profile.id
                        ) {
                            select(profile)
                        } onRemove: {
                            appState.removeProfile(profile)
                        }
                        .disabled(signingInID != nil)
                    }

                    AddProfileCard {
                        appState.beginAddingProfile()
                    }
                    .disabled(signingInID != nil)
                }
                .padding(.horizontal, LayoutSpacing.screenEdge)
                .padding(.vertical, LayoutSpacing.large)
            }
            .scrollClipDisabled()
            .defaultScrollAnchor(.center)
            .focusSection()

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }
        }
    }

    private func select(_ profile: Profile) {
        errorMessage = nil
        signingInID = profile.id
        Task {
            defer { signingInID = nil }
            do {
                try await appState.selectProfile(profile)
            } catch {
                errorMessage = Strings.Profiles.couldntReachServer(profile.serverName)
            }
        }
    }
}

#Preview {
    ProfileSelectView()
        .environment(AppState())
}
