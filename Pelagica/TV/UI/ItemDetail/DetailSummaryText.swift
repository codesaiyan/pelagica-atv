//
//  DetailSummaryText.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct DetailSummaryText: View {
    let media: BaseItemDto

    var body: some View {
        Text(media.overview ?? "")
            .font(.bodyText)
            .foregroundStyle(.textPrimary.opacity(0.85))
            .lineSpacing(6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
