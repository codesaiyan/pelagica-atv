//
//  SkipGlyph.swift
//  Pelagica
//

import Foundation

/// The SF Symbol a jump of a given length draws itself with.
/// SF Symbols only ships numbered skip glyphs at these steps, so other lengths use the plain glyph.
nonisolated enum SkipGlyph {
    static let numbered: Set<Int> = [5, 10, 15, 30, 45, 60, 75, 90]

    /// `direction` negative is back, anything else forward. `seconds` is a magnitude.
    static func name(seconds: Int, direction: Int) -> String {
        let base = direction < 0 ? "gobackward" : "goforward"
        return numbered.contains(seconds) ? "\(base).\(seconds)" : base
    }
}
