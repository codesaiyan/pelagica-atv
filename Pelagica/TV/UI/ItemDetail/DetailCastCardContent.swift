//
//  DetailCastCardContent.swift
//  Pelagica
//

import SwiftUI

struct DetailCastCardContent: View {
    let member: DetailCastMember
    let isFocused: Bool

    var body: some View {
        VStack(spacing: LayoutMetrics.cardLabelSpacing) {
            DetailCastAvatar(member: member, isFocused: isFocused)
                .cardFocusStyle(isFocused: isFocused)

            DetailCastLabels(member: member, isFocused: isFocused)
        }
        .frame(width: LayoutMetrics.castCardWidth)
        .accessibilityElement(children: .combine)
    }
}
