//
//  SettingsView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct SettingsView: View {
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @State private var currentIconName: String? = UIApplication.shared.alternateIconName

    private let icons: [AppIconOption] = [
        AppIconOption(name: nil, assetName: "AppIconDefault", label: Strings.Sidebar.appIconClassic),
        AppIconOption(name: "AppIconPride", assetName: "AppIconPride", label: Strings.Sidebar.appIconPride),
        AppIconOption(name: "AppIconLight", assetName: "AppIconLight", label: Strings.Sidebar.appIconClassicLight)
    ]

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        NavigationStack(path: $navigationCoordinator.settingsPath) {
            SettingsContent(
                icons: icons,
                currentIconName: currentIconName,
                onSelectIcon: { changeAppIcon(to: $0) }
            )
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .attributions:
                    AttributionsView()
                case .licenses:
                    LicensesView()
                case .license(let license):
                    LicenseDetailView(license: license)
                }
            }
        }
    }

    // MARK: - App Icon section

    private func changeAppIcon(to iconName: String?) {
        guard UIApplication.shared.supportsAlternateIcons else { return }

        UIApplication.shared.setAlternateIconName(iconName) { error in
            if let error {
                print("Failed to change icon: \(error.localizedDescription)")
            } else {
                Task { @MainActor in
                    currentIconName = iconName
                }
            }
        }
    }
}
