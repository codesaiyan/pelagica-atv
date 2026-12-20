//
//  AddProfileCard.swift
//  Pelagica
//

import IdentifiedCollections
import NukeUI
import SwiftUI

struct AddProfileCard: View {
    let action: () -> Void

    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            Button(action: action) {
                Image(systemName: "plus")
                    .font(.iconLargeSemibold)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 200, height: 200)
                    .background(Color.white.opacity(0.08), in: .circle)
                    .overlay {
                        AnyShape(.circle).stroke(Color.white.opacity(0.15), lineWidth: 1.5)
                    }
            }
            .buttonStyle(PelagicaCircleButtonStyle(diameter: 200))

            Text(Strings.Profiles.addProfile)
                .font(.heading)
                .foregroundStyle(.white)
                .frame(width: 240)
            // Keeps the label aligned with the profile cards' two-line captions.
            Color.clear.frame(height: 24)
        }
    }
}
