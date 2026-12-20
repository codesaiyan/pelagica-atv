//
//  HomeHeroSummary.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeHeroSummary: View {
    let item: BaseItemDto

    @ViewBuilder
    var body: some View {
        if let overview = item.overview, !overview.isEmpty {
            Text(overview)
                .font(.bodyText)
                .foregroundStyle(.textSecondary)
                .lineLimit(3, reservesSpace: true)
        }
    }
}
