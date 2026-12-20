//
//  DetailCastPlaceholder.swift
//  Pelagica
//

import SwiftUI

struct DetailCastPlaceholder: View {
    let avatarSize: CGFloat

    var body: some View {
        Image(systemName: "person.fill")
            .font(.system(size: avatarSize * 0.4))
            .foregroundStyle(.textTertiary)
    }
}
