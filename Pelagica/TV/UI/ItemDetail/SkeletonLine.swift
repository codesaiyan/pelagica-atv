//
//  SkeletonLine.swift
//  Pelagica
//

import SwiftUI

struct SkeletonLine: View {
    let font: Font
    let fraction: CGFloat

    var body: some View {
        Text(verbatim: " ")
            .font(font)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.surfaceSubtle)
                    .scaleEffect(x: fraction, y: 0.55, anchor: .leading)
            }
    }
}
