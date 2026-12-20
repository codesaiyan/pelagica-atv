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
        HStack(alignment: .top, spacing: 60) {
            PersonDetailPortraitImage(model: model)
                .focusable()
                .focused(isHeroFocused)
                .prefersDefaultFocus(true, in: heroNamespace)

            VStack(alignment: .leading, spacing: 24) {
                Text(model.name)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(.white)

                if !model.facts.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.facts, id: \.label) { fact in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(fact.label)
                                    .foregroundStyle(.white.opacity(0.6))
                                Text(fact.value)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .font(.system(size: 24, weight: .medium))
                }

                if model.hasBiography, let overview = model.person?.overview {
                    Text(overview)
                        .font(.system(size: 26))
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
