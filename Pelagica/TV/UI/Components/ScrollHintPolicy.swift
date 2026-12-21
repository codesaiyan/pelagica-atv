//
//  ScrollHintPolicy.swift
//  Pelagica
//
//  Visibility rules for the tvOS fold marker on detail pages.
//

import CoreGraphics

nonisolated enum ScrollHintPolicy {
    /// Any real scroll hides the hint; 8pt absorbs focus-engine jitter at rest.
    static let hideThreshold: CGFloat = 8

    static func isVisible(scrollOffset: CGFloat, belowFoldHeight: CGFloat, hasSettled: Bool) -> Bool {
        hasSettled && belowFoldHeight > 0 && scrollOffset < hideThreshold
    }

    static func isHomeHintVisible(isShowcase: Bool, hasCurrentSlide: Bool, hasRows: Bool) -> Bool {
        isShowcase && hasCurrentSlide && hasRows
    }
}
