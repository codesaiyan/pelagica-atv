//
//  PersonDetailBiographySheet.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct PersonDetailBiographySheet: View {
    let model: PersonDetailModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                Text(model.person?.name ?? model.route.name ?? "")
                    .font(.sheetTitle)
                Text(model.person?.overview ?? "")
                    .font(.bodyText)
            }
            .frame(maxWidth: 1200, alignment: .leading)
            .padding(LayoutSpacing.page)
            .focusable()
        }
    }
}
