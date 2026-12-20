//
//  SnappingRow.swift
//  Pelagica
//

import SwiftUI

struct SnappingRow: ViewModifier {
    let id: AnyHashable
    let snapping: RowSnapping

    @State private var top: CGFloat?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(RowSnapping.contentSpace)).minY } action: {
                top = $0
                snapping.rowTops[id] = $0
            }
            .onAppear { snapping.rowTops[id] = top }
            .onDisappear { snapping.rowTops[id] = nil }
    }
}
