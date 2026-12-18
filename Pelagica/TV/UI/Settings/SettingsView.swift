//
//  SettingsView.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var currentIconName: String? = UIApplication.shared.alternateIconName
    @State private var cacheBytes = 0
    
    private let icons: [AppIconOption] = [
        AppIconOption(name: nil, assetName: "AppIconDefault", label: Strings.Sidebar.appIconClassic),
        AppIconOption(name: "AppIconPride", assetName: "AppIconPride", label: Strings.Sidebar.appIconPride),
        AppIconOption(name: "AppIconLight", assetName: "AppIconLight", label: Strings.Sidebar.appIconClassicLight),
    ]
    
    var body: some View {
        NavigationStack {
            content
        }
    }
    
    private var content: some View {
        ZStack {
            PelagicaBackground()
            
            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    Text(Strings.Settings.title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    SettingsSection(title: Strings.Settings.accountSectionTitle) {
                        profileSection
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
                                    changeAppIcon(to: icon.name)
                                }
                            }
                        
                            Spacer()
                        }
                    }
                    
                    SettingsSection(title: "Storage") {
                        cacheSection
                    }

                    configurationNotice
                
                    SettingsSection(title: Strings.Settings.aboutSectionTitle) {
                        aboutSection
                    }
                }
                .padding(60)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
    
    // MARK: - Storage

    private var cacheSection: some View {
        HStack(spacing: 20) {
            Text(cacheText)
                .foregroundStyle(.secondary)
                .font(.system(size: 24))

            Spacer()

            Button("Clear") {
                Task {
                    await HTTPCaching.clearAll()
                    ShelfCache.clear()
                    await appState.mirror.clearCache()
                    cacheBytes = 0
                }
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
        }
        .task {
            async let http = HTTPCaching.diskUsage()
            async let mirror = appState.mirror.diskUsage()
            cacheBytes = await http + mirror
        }
    }

    private var cacheText: String {
        let pictures = ImageCache.shared.totalCount
        guard cacheBytes > 0 else { return "No posters or rows kept on this device." }
        return "\(cacheBytes / 1_000_000) MB of posters, rows and library cache on disk, \(pictures) posters in memory."
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
        return "\(version) (\(build))"
    }
    
    // MARK: - Configuration notice

    private var configurationNotice: some View {
        HStack(alignment: .center, spacing: 20) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 32))
                .foregroundStyle(.white)

            Text(Strings.Settings.configurationNotice("https://pelagica.app/docs/configuration"))
                .foregroundStyle(.secondary)
                .font(.system(size: 24))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - About section
    
    private var aboutSection: some View {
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
    
    // MARK: - Profile section
    
    private var profileSection: some View {
        HStack(spacing: 15) {
            ProfileImageView(url: userProfileImageUrl)
                .frame(width: 80, height: 80)
            
            VStack(alignment: .leading, spacing: 5) {
                Text(appState.currentUser?.name ?? Strings.Sidebar.unknownUser)
                    .foregroundStyle(.white)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                
                Text((appState.serverName ?? Strings.Player.unknown) + " ⋅ " + (appState.client?.configuration.url.absoluteString ?? Strings.Player.unknown))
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
        guard let id = appState.currentUser?.id, let tag = appState.currentUser?.primaryImageTag, let client = appState.client else { return nil }
        let request = Paths.getUserImage(parameters: Paths.GetUserImageParameters(
            userID: id,
            tag: tag
        ))
        return client.url(with: request, queryAPIKey: true)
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

private struct AppIconOption: Identifiable {
    let name: String?
    let assetName: String
    let label: String
    
    var id: String { name ?? "default" }
}

private struct AppIconButton: View {
    let icon: AppIconOption
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            Button(action: action) {
                Image(icon.assetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 200, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(isSelected ? Color.white : Color.white.opacity(0.1), lineWidth: isSelected ? 3 : 1)
                    )
            }
            .buttonStyle(.card)
            
            Text(icon.label)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isSelected ? .white : .secondary)
        }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.secondary)
            
            content
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        }
        .frame(alignment: .leading)
        .focusSection()
    }
}

private struct ProfileImageView: View {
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
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
}
