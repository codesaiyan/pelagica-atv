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
    var rowCount = 0
    var offset: CGFloat = 0

    func target(toward proposed: CGFloat, viewportHeight: CGFloat) -> CGFloat? {
        if rowCount > 0, viewportHeight > 0 {
            return uniformTarget(toward: proposed, viewportHeight: viewportHeight)
        }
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

    /// Lazy rows are not all measured. Every row is one viewport tall, so tops follow
    /// from the row count and height without measuring off-screen rows.
    private func uniformTarget(toward proposed: CGFloat, viewportHeight: CGFloat) -> CGFloat {
        let rawCurrent = Int((offset / viewportHeight).rounded())
        let current = min(max(rawCurrent, 0), rowCount - 1)
        let currentTop = CGFloat(current) * viewportHeight
        if abs(proposed - offset) < 1, abs(currentTop - offset) < 1 {
            return currentTop
        }
        if proposed >= offset {
            let proposedBottom = proposed + viewportHeight
            var best = current
            var bestDistance = abs(CGFloat(current + 1) * viewportHeight - proposedBottom)
            if current + 1 < rowCount {
                for index in (current + 1)..<rowCount {
                    let distance = abs(CGFloat(index + 1) * viewportHeight - proposedBottom)
                    if distance < bestDistance {
                        best = index
                        bestDistance = distance
                    }
                }
            }
            return CGFloat(best) * viewportHeight
        }
        var best = 0
        var bestDistance = abs(proposed)
        if current > 0 {
            for index in 1...current {
                let distance = abs(CGFloat(index) * viewportHeight - proposed)
                if distance < bestDistance {
                    best = index
                    bestDistance = distance
                }
            }
        }
        return CGFloat(best) * viewportHeight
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
