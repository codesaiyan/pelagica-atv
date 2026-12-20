//
//  PersonDetailHeroSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct PersonDetailHeroSection: View {
    let model: PersonDetailModel
    var isHeroFocused: FocusState<Bool>.Binding
    let heroNamespace: Namespace.ID

    var body: some View {
        HStack(alignment: .top, spacing: LayoutSpacing.page) {
            PersonDetailPortraitImage(model: model)
                .focusable()
                .focused(isHeroFocused)
                .prefersDefaultFocus(true, in: heroNamespace)

            VStack(alignment: .leading, spacing: LayoutSpacing.section) {
                Text(model.name)
                    .font(.heroTitle)
                    .foregroundStyle(.white)

                if !model.facts.isEmpty {
                    VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
                        ForEach(model.facts, id: \.label) { fact in
                            HStack(alignment: .firstTextBaseline, spacing: LayoutSpacing.medium) {
                                Text(fact.label)
                                    .foregroundStyle(.white.opacity(0.6))
                                Text(fact.value)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .font(.cardTitle)
                }

                if model.hasBiography, let overview = model.person?.overview {
                    Text(overview)
                        .font(.bodyText)
                        .foregroundStyle(.white)
                        .lineLimit(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 1100, alignment: .leading)
                }
            }

            Spacer(minLength: 0)
        }
    }
}
