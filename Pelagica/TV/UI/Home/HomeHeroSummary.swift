//
//  HomeHeroSummary.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeHeroSummary: View {
    let item: BaseItemDto

    private var taglines: [String] {
        (item.taglines ?? []).filter { !$0.isEmpty }
    }

    @ViewBuilder
    var body: some View {
        if !taglines.isEmpty {
            Text(taglines.joined(separator: "\n"))
                .font(.bodyText)
                .foregroundStyle(.textSecondary)
                .lineLimit(1, reservesSpace: true)
        }
    }
}
