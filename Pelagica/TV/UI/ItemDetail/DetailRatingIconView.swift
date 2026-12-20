//
//  DetailRatingIconView.swift
//  Pelagica
//

import SwiftUI

struct DetailRatingIconView: View {
    let kind: DetailRatingLabel.Kind
    var iconHeight: CGFloat = 18

    @ViewBuilder
    var body: some View {
        switch kind {
        case .community:
            Image(systemName: "star.fill")
                .foregroundStyle(.yellow)
                .font(.system(size: iconHeight))
        case let .critics(value):
            let fresh = value >= 60
            Image(fresh ? "RatingTomatoFresh" : "RatingTomatoRotten")
                .resizable()
                .scaledToFit()
                .frame(height: iconHeight)
        }
    }
}
