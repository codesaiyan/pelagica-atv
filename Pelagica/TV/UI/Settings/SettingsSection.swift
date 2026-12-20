//
//  SettingsSection.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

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
