//
//  HomeRowTitleOffset.swift
//  Pelagica
//
//  Reports the active row title's top offset inside its row page, so the
//  browsing hero details can sit above the title.
//

import SwiftUI

nonisolated enum HomeRowPageSpace {
    static func name(for rowID: String) -> String {
        "HomeRowPage.\(rowID)"
    }
}

struct HomeRowTitleOffsetModifier: ViewModifier {
    let rowID: String
    let isActive: Bool
    let titleOffset: Binding<CGFloat?>?

    @State private var offset: CGFloat?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(HomeRowPageSpace.name(for: rowID))).minY
            } action: { newOffset in
                offset = newOffset
                publishIfActive()
            }
            .onChange(of: isActive) { _, _ in
                publishIfActive()
            }
    }

    private func publishIfActive() {
        guard isActive, let offset else { return }
        titleOffset?.wrappedValue = offset
    }
}
