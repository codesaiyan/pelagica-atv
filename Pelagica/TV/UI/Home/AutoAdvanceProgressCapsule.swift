//
//  AutoAdvanceProgressCapsule.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct AutoAdvanceProgressCapsule: View {
    let startedAt: Date?
    let interval: Duration

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: startedAt == nil)) { context in
            Capsule()
                .fill(.white.opacity(0.3))
                .overlay(alignment: .leading) {
                    Canvas { graphics, size in
                        let width = max(size.height, size.width * progress(at: context.date))
                        graphics.fill(
                            Capsule().path(in: CGRect(x: 0, y: 0, width: width, height: size.height)),
                            with: .color(.white)
                        )
                    }
                }
                .clipShape(Capsule())
        }
    }

    private func progress(at date: Date) -> CGFloat {
        guard let startedAt else { return 1 }
        let seconds = Double(interval.components.seconds) + Double(interval.components.attoseconds) / 1e18
        return min(max(date.timeIntervalSince(startedAt) / seconds, 0), 1)
    }
}
