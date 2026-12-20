//
//  HeroResumeProgress.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

/// Showcase resume bar: a slim capsule track filling with progress.
struct HeroResumeProgress: View {
    let progress: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.25))
            Canvas { context, size in
                let width = size.width * min(max(progress, 0), 1)
                context.fill(
                    Capsule().path(in: CGRect(x: 0, y: 0, width: width, height: size.height)),
                    with: .color(.white)
                )
            }
        }
    }
}
