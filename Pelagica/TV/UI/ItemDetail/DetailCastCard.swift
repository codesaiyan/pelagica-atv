//
//  DetailCastCard.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailCastCard: View {
    let member: DetailCastMember
    var focusRequest = 0
    let onSelect: (() -> Void)?

    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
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
        .task(id: focusRequest) {
            guard focusRequest > 0 else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            isFocused = true
        }
    }
}
