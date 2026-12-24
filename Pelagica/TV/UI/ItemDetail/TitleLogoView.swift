//
//  TitleLogoView.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

/// The title's logo when it is loaded, its name otherwise. The owner loads the
/// logo with the backdrop, so both appear in the same frame.
struct TitleLogoView: View {
    let title: String
    let logo: CGImage?
    let maxSize: CGSize
    var alignment: Alignment = .bottomLeading
    /// Sizes the view to the logo itself rather than to `maxSize`, so a wide,
    /// short logo leaves no empty band.
    var hugsLogo = false

    var body: some View {
        ZStack(alignment: alignment) {
            if let logo {
                logoImage(logo)
                    .shadow(color: .black.opacity(0.4), radius: 8)
            } else {
                Text(title)
                    .font(.heroTitle)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(textAlignment)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: alignment)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func logoImage(_ logo: CGImage) -> some View {
        let fitted = Image(decorative: logo, scale: 1)
            .resizable()
            .scaledToFit()
        if hugsLogo {
            FittedLogoLayout(maxSize: maxSize) { fitted }
        } else {
            fitted.frame(maxWidth: maxSize.width, maxHeight: maxSize.height, alignment: alignment)
        }
    }

    private var textAlignment: TextAlignment {
        switch alignment.horizontal {
        case .center: .center
        case .trailing: .trailing
        default: .leading
        }
    }
}
