//
//  SettingsCacheSection.swift
//  Pelagica
//

import Nuke
import SwiftUI

struct SettingsCacheSection: View {
    @Environment(AppState.self) private var appState
    @State private var cacheBytes = 0

    var body: some View {
        HStack(spacing: LayoutSpacing.roomy) {
            Text(cacheText)
                .foregroundStyle(.secondary)
                .font(.bodyRegular)

            Spacer()

            Button("Clear") {
                Task {
                    await HTTPCaching.clearAll()
                    await ShelfCache.clear()
                    await appState.mirror.clearCache()
                    cacheBytes = 0
                }
            }
            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
        }
        .task {
            async let http = HTTPCaching.diskUsage()
            async let shelf = ShelfCache.diskUsage()
            async let mirror = appState.mirror.diskUsage()
            cacheBytes = await http + shelf + mirror
        }
    }

    private var cacheText: String {
        let pictures = ImageCache.shared.totalCount
        guard cacheBytes > 0 else { return "No posters or rows kept on this device." }
        return "\(cacheBytes / 1_000_000) MB of posters, rows and library cache on disk, \(pictures) posters in memory."
    }
}
