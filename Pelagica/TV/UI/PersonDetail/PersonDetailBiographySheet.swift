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
            VStack(alignment: .leading, spacing: 32) {
                Text(model.person?.name ?? model.route.name ?? "")
                    .font(.system(size: 48, weight: .bold))
                Text(model.person?.overview ?? "")
                    .font(.system(size: 26))
            }
            .frame(maxWidth: 1200, alignment: .leading)
            .padding(60)
            .focusable()
        }
    }
}
