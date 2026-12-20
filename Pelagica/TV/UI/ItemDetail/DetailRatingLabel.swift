//
//  DetailRatingLabel.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct DetailRatingLabel: View {
    enum Kind {
        case community(Double)
        case critics(Double)
    }

    let kind: Kind
    var iconHeight: CGFloat = 18

    var body: some View {
        HStack(spacing: LayoutSpacing.compact) {
            DetailRatingIconView(kind: kind, iconHeight: iconHeight)
            Text(verbatim: formattedValue)
                .font(.facts.weight(.medium))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityLabel))
    }

    private var formattedValue: String {
        switch kind {
        case let .community(value):
            value.formatted(.number.precision(.fractionLength(1)))
        case let .critics(value):
            "\(value.formatted(.number.precision(.fractionLength(0))))%"
        }
    }

    private var accessibilityLabel: String {
        switch kind {
        case .community:
            "\(DetailStrings.communityRating), \(formattedValue)"
        case .critics:
            "\(DetailStrings.criticsRating), \(formattedValue)"
        }
    }
}
