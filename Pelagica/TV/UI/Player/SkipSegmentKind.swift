//
//  SkipSegmentKind.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

enum SkipSegmentKind {
    case intro
    case outro

    var title: String {
        switch self {
        case .intro: return Strings.Player.skipintro
        case .outro: return Strings.Player.skipoutro
        }
    }
}
