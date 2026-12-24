//
//  MediaHeroContentView.swift
//  Pelagica
//

import CoreGraphics
import JellyfinAPI
import SwiftUI

struct MediaHeroContentView: View {
    let media: BaseItemDto
    let title: String
    let logo: CGImage?
    let facts: DetailMediaFacts
    let badges: [String]
    let summary: String?
    let onExpandSummary: (() -> Void)?
    var reservedLines: HeroLines = []

    var body: some View {
        HeroContentTransitionView(item: media) { media in
            MediaHeroDetailsView(
                media: media,
                title: title,
                logo: logo,
                facts: facts,
                badges: badges,
                summary: summary,
                onExpandSummary: onExpandSummary,
                reservedLines: reservedLines
            )
        }
    }
}
