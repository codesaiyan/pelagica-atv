//
//  DetailRoundIcon.swift
//  Pelagica
//

import SwiftUI

/// Icon of a compact action button beside Play. A fixed box keeps every icon the same size,
/// a little shorter than Play, whatever the glyph's own height.
struct DetailRoundIcon: View {
    let systemImage: String
    var isLoading = false

    var body: some View {
        ZStack {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .opacity(isLoading ? 0 : 1)
            if isLoading {
                ProgressView()
                    .scaleEffect(0.5)
            }
        }
        .frame(width: 28, height: 28)
    }
}
