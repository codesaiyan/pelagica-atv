//
//  DetailCastCard.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailCastCard: View {
    let member: DetailCastMember
    let onSelect: (() -> Void)?

    @FocusState private var isFocused: Bool

    var body: some View {
        if let onSelect {
            Button(action: onSelect) {
                DetailCastCardContent(member: member, isFocused: isFocused)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlainActionButtonStyle())
            .focused($isFocused)
            .focusEffectDisabled()
        } else {
            DetailCastCardContent(member: member, isFocused: isFocused)
        }
    }
}
