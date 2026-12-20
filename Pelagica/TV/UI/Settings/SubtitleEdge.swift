//
//  SubtitleEdge.swift
//  Pelagica
//

import SwiftUI

struct SubtitleEdge: ViewModifier {
    let edge: SubtitleStyle.Edge

    func body(content: Content) -> some View {
        switch edge {
        case .none:
            content
        case .outline:
            content
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .shadow(color: .black, radius: 0, x: -1, y: -1)
                .shadow(color: .black, radius: 0, x: 1, y: -1)
                .shadow(color: .black, radius: 0, x: -1, y: 1)
        case .dropShadow:
            content.shadow(color: .black.opacity(0.85), radius: 1, x: 0, y: 2)
        case .outlineAndShadow:
            content
                .shadow(color: .black.opacity(0.8), radius: 0.5, x: 0, y: 0)
                .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1.5)
        }
    }
}
