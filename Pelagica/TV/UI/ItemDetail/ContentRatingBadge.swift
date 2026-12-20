//
//  ContentRatingBadge.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct ContentRatingBadge: View {
    let text: String

    var body: some View {
        OutlinedBadge(text: text)
            .accessibilityLabel(Text(DetailStrings.contentRating(text)))
    }
}
