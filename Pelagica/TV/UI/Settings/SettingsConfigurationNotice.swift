//
//  SettingsConfigurationNotice.swift
//  Pelagica
//

import SwiftUI

struct SettingsConfigurationNotice: View {
    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            Image(systemName: "info.circle.fill")
                .font(.noticeIcon)
                .foregroundStyle(.white)

            Text(Strings.Settings.configurationNotice("https://pelagica.app/docs/configuration"))
                .foregroundStyle(.secondary)
                .font(.bodyRegular)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }
}
