//
//  LayoutSpacing.swift
//  Pelagica
//
//  One place for padding and stack spacing. tvOS uses a fixed 10-foot layout,
//  so the scale is in points instead of user-scaled values.
//

import CoreGraphics

enum LayoutSpacing {
    static let none: CGFloat = 0
    static let hairline: CGFloat = 2
    static let tight: CGFloat = 4
    static let compact: CGFloat = 6
    static let snug: CGFloat = 8
    static let close: CGFloat = 10
    static let medium: CGFloat = 12
    static let menuRowGap: CGFloat = 14
    static let regular: CGFloat = 16
    static let panelSectionGap: CGFloat = 18
    static let roomy: CGFloat = 20
    static let section: CGFloat = 24
    static let panelInset: CGFloat = 28
    static let large: CGFloat = 32
    static let xLarge: CGFloat = 40
    static let xxLarge: CGFloat = 48
    static let page: CGFloat = 60
    static let pillVertical: CGFloat = 14
    static let screenEdge: CGFloat = 80
    static let topInset: CGFloat = 100
    static let topBarInset: CGFloat = 112
}
