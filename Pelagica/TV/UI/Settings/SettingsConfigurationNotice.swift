//
//  SettingsConfigurationNotice.swift
//  Pelagica
//

import SwiftUI

struct SettingsConfigurationNotice: View {
    var body: some View {
        HStack(alignment: .center, spacing: LayoutSpacing.roomy) {
            Image(systemName: "info.circle.fill")
                .font(.noticeIcon)
                .foregroundStyle(.white)

            Text(Strings.Settings.configurationNotice("https://pelagica.app/docs/configuration"))
                .foregroundStyle(.secondary)
                .font(.bodyRegular)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LayoutSpacing.section)
        .padding(.vertical, LayoutSpacing.section)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }
}
