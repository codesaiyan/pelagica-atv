//
//  SettingsView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct SettingsView: View {
    @State private var currentIconName: String? = UIApplication.shared.alternateIconName

    private let icons: [AppIconOption] = [
        AppIconOption(name: nil, assetName: "AppIconDefault", label: Strings.Sidebar.appIconClassic),
        AppIconOption(name: "AppIconPride", assetName: "AppIconPride", label: Strings.Sidebar.appIconPride),
        AppIconOption(name: "AppIconLight", assetName: "AppIconLight", label: Strings.Sidebar.appIconClassicLight)
    ]

    var body: some View {
        NavigationStack {
            SettingsContent(
                icons: icons,
                currentIconName: currentIconName,
                onSelectIcon: { changeAppIcon(to: $0) }
            )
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

struct AppIconOption: Identifiable {
    let name: String?
    let assetName: String
    let label: String

    var id: String { name ?? "default" }
}

struct AppIconButton: View {
    let icon: AppIconOption
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: LayoutSpacing.medium) {
                Image(icon.assetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 200, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(isSelected ? Color.white : Color.white.opacity(0.1), lineWidth: isSelected ? 3 : 1)
                    )

                Text(icon.label)
                    .font(.eyebrow)
                    .foregroundStyle(isSelected ? .white : .secondary)
            }
        }
        .buttonStyle(.card)
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            Text(title)
                .font(.sectionLabel)
                .foregroundStyle(.secondary)

            content
                .padding(.horizontal, LayoutSpacing.section)
                .padding(.vertical, LayoutSpacing.section)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        }
        .frame(alignment: .leading)
        .focusSection()
    }
}

struct ProfileImageView: View {
    let url: URL?

    var body: some View {
        LazyImage(request: ArtworkImage.request(for: url)) { state in
            if let image = state.image {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.white.opacity(0.3))
                    .background(Color.white.opacity(0.06))
            }
        }
        .clipShape(.circle)
        .overlay {
            AnyShape(.circle).stroke(Color.white.opacity(0.1), lineWidth: 1)
        }
    }
}
