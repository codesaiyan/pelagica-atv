//
//  DetailCastLabels.swift
//  Pelagica
//

import SwiftUI

struct DetailCastLabels: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let member: DetailCastMember
    let isFocused: Bool

    private let avatarSize = LayoutMetrics.castAvatarSize

    var body: some View {
        VStack(spacing: LayoutSpacing.hairline) {
            Text(member.name)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(2)
            if let character = member.character {
                Text(character)
                    .font(.cardMetadata)
                    .foregroundStyle(.textSecondary)
                    .opacity(isFocused ? 1 : 0.32 / 0.65)
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        // Follows the bottom edge of the focused avatar so the lifted photo does not cover its caption.
        .offset(y: isFocused && !reduceMotion ? avatarSize * (CardFocusStyle.focusedScale - 1) / 2 : 0)
        .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: isFocused)
    }
}
