//
//  FittedLogoLayout.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

/// Offers the logo its whole box and takes only the size it fits to.
struct FittedLogoLayout: Layout {
    let maxSize: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(fittingProposal(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: fittingProposal(proposal))
    }

    private func fittingProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: min(proposal.width ?? maxSize.width, maxSize.width), height: maxSize.height)
    }
}
