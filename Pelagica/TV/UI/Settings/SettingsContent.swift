//
//  SettingsContent.swift
//  Pelagica
//

import SwiftUI

struct SettingsContent: View {
    let icons: [AppIconOption]
    let currentIconName: String?
    let onSelectIcon: (String?) -> Void

    var body: some View {
        ZStack {
            PelagicaBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: LayoutSpacing.xLarge) {
                    Text(Strings.Settings.title)
                        .font(.screenTitle)
                        .foregroundStyle(.white)

                    SettingsSection(title: Strings.Settings.accountSectionTitle) {
                        SettingsProfileSection()
                    }

                    SettingsSection(title: Strings.Common.subtitles) {
                        SubtitleStyleSettings()
                    }

                    SettingsSection(title: Strings.Settings.playback) {
                        SettingsPlaybackSection()
                    }

                    SettingsSection(title: Strings.Sidebar.appIcon) {
                        HStack(spacing: LayoutSpacing.large) {
                            ForEach(icons) { icon in
                                AppIconButton(
                                    icon: icon,
                                    isSelected: currentIconName == icon.name
                                ) {
                                    onSelectIcon(icon.name)
                                }
                            }

                            Spacer()
                        }
                    }

                    SettingsSection(title: "Storage") {
                        SettingsCacheSection()
                    }

                    SettingsConfigurationNotice()

                    SettingsSection(title: Strings.Settings.aboutSectionTitle) {
                        SettingsAboutSection()
                    }
                }
                .padding(LayoutSpacing.page)
                // Clear the floating bar at the root; subpages hide the bar.
                .padding(.top, PelagicaTheme.topBarContentTopInset)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
}
