//
//  CardFocusMode.swift
//  Pelagica
//

import SwiftUI

/// How a card draws focus.
enum CardFocusMode {
    /// The platform's own tvOS focus effect, as Apple's apps use.
    case system
    /// Pelagica's own halo, for surfaces that need it.
    case halo
}
