//
//  SettingsPlaybackSection.swift
//  Pelagica
//

import SwiftUI

struct SettingsPlaybackSection: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
            Toggle(isOn: Binding(
                get: { appState.playbackPreferences.showScrubPreview },
                set: { appState.playbackPreferences.showScrubPreview = $0 }
            )) {
                VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                    Text(Strings.Settings.scrubPreview)
                    Text(Strings.Settings.scrubPreviewSubtitle)
                        .font(.calloutText)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(PelagicaToggleStyle())
            .padding(.horizontal, -LayoutSpacing.roomy)

            if appState.playbackPreferences.showScrubPreview {
                Toggle(isOn: Binding(
                    get: { appState.playbackPreferences.preferServerTrickplay },
                    set: { appState.playbackPreferences.preferServerTrickplay = $0 }
                )) {
                    VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                        Text(Strings.Settings.serverTrickplay)
                        Text(Strings.Settings.serverTrickplaySubtitle)
                            .font(.calloutText)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(PelagicaToggleStyle())
                .padding(.horizontal, -LayoutSpacing.roomy)
            }
        }
    }
}
