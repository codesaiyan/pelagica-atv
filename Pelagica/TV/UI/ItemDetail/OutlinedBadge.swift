//
//  OutlinedBadge.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct OutlinedBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.badge)
            .foregroundStyle(.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, LayoutSpacing.close)
            .padding(.vertical, LayoutSpacing.tight)
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(.strokeSubtle, lineWidth: 1)
            }
    }
}
