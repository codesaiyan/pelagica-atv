//
//  MediaHubSection.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct MediaHubSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            Text(title)
                .font(.sectionTitle)
                .foregroundStyle(.textPrimary)

            content
        }
    }
}
