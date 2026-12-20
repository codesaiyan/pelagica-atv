//
//  SettingsAboutSection.swift
//  Pelagica
//

import SwiftUI

struct SettingsAboutSection: View {
    var body: some View {
        HStack(spacing: 15) {
            Text("\(Strings.Settings.versionLabel) \(appVersionString)")
                .foregroundStyle(.white)
                .font(.system(size: 28, weight: .semibold))

            Spacer()

            NavigationLink {
                AttributionsView()
            } label: {
                Text(Strings.Settings.attributionsTitle)
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .plain))
            .frame(maxWidth: 320)
        }
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
        return "\(version) (\(build))"
    }
}
