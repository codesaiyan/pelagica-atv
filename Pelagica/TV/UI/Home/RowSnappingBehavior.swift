//
//  RowSnappingBehavior.swift
//  Pelagica
//

import SwiftUI

struct RowSnappingBehavior: ScrollTargetBehavior {
    let snapping: RowSnapping

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        MainActor.assumeIsolated {
            let proposed = target.rect.minY
            if let top = snapping.target(toward: proposed, viewportHeight: context.containerSize.height) {
                target.rect.origin.y = top
            }
        }
    }
}
