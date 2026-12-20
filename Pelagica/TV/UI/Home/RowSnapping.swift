//
//  RowSnapping.swift
//  Pelagica
//
//  Focus scrolling for a vertical stack of rows that moves one row per press
//  and lands on the top of the row, title included.
//

import SwiftUI

@MainActor
final class RowSnapping {
    nonisolated static let contentSpace = "RowSnapping.content"

    var rowTops: [AnyHashable: CGFloat] = [:]
    var offset: CGFloat = 0

    func target(toward proposed: CGFloat, viewportHeight: CGFloat) -> CGFloat? {
        let tops = rowTops.values.sorted()
        guard let current = tops.indices.min(by: { abs(tops[$0] - offset) < abs(tops[$1] - offset) }) else {
            return nil
        }
        if abs(proposed - offset) < 1, abs(tops[current] - offset) < 1 {
            return tops[current]
        }
        if proposed >= offset {
            let proposedBottom = proposed + viewportHeight
            let index = tops.indices[current...].min { lhs, rhs in
                abs(bottom(of: lhs, in: tops, viewportHeight: viewportHeight) - proposedBottom)
                    < abs(bottom(of: rhs, in: tops, viewportHeight: viewportHeight) - proposedBottom)
            }
            return index.map { tops[$0] }
        }
        return tops[...current].min { abs($0 - proposed) < abs($1 - proposed) }
    }

    private func bottom(of index: Int, in tops: [CGFloat], viewportHeight: CGFloat) -> CGFloat {
        tops.indices.contains(index + 1) ? tops[index + 1] : tops[index] + viewportHeight
    }
}

extension View {
    func snapsToRows(_ snapping: RowSnapping) -> some View {
        scrollTargetBehavior(RowSnappingBehavior(snapping: snapping))
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                snapping.offset = offset
            }
    }

    func rowSnappingContent() -> some View {
        coordinateSpace(.named(RowSnapping.contentSpace))
    }

    func snappingRow(_ id: some Hashable, in snapping: RowSnapping) -> some View {
        modifier(SnappingRow(id: AnyHashable(id), snapping: snapping))
    }
}
