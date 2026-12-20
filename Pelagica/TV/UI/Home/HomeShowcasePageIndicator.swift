//
//  HomeShowcasePageIndicator.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeShowcasePageIndicator: View {
    let index: Int
    let count: Int
    let autoAdvanceStartedAt: Date?

    var body: some View {
        HStack(spacing: LayoutSpacing.medium) {
            ForEach(0 ..< count, id: \.self) { page in
                if page == index {
                    AutoAdvanceProgressCapsule(startedAt: autoAdvanceStartedAt, interval: .seconds(8))
                        .frame(width: 24, height: 6)
                } else {
                    AnyShape(.circle)
                        .fill(.white.opacity(0.35))
                        .frame(width: 6, height: 6)
                }
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel(Text("Page \(index + 1) of \(count)"))
    }
}
