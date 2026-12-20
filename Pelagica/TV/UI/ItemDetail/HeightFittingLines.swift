//
//  HeightFittingLines.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct HeightFittingLines<Content: View>: View {
    let lineLimit: Int
    var isEnabled = true
    @ViewBuilder let content: (Int) -> Content

    var body: some View {
        if isEnabled {
            ViewThatFits(in: .vertical) {
                ForEach((1 ... lineLimit).reversed(), id: \.self) { lines in
                    content(lines)
                }
                Color.clear.frame(height: 0)
            }
        } else {
            content(lineLimit)
        }
    }
}
