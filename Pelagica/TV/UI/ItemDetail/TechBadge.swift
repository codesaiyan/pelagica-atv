//
//  TechBadge.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct TechBadge: View {
    let text: String

    var body: some View {
        OutlinedBadge(text: text)
    }
}
