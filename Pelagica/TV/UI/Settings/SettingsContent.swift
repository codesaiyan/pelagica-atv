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
                VStack(alignment: .leading, spacing: 40) {
                    Text(Strings.Settings.title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    SettingsSection(title: Strings.Settings.accountSectionTitle) {
                        SettingsProfileSection()
                    }

                    SettingsSection(title: Strings.Common.subtitles) {
                        SubtitleStyleSettings()
                    }

                    SettingsSection(title: Strings.Sidebar.appIcon) {
                        HStack(spacing: 34) {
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
                .padding(60)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
}
