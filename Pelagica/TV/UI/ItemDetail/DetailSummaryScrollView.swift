//
//  DetailSummaryScrollView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Plain text has nothing to move focus to, so the remote scrolls it directly.
struct DetailSummaryScrollView: View {
    let media: BaseItemDto

    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var scrollOffset: CGFloat = 0
    @State private var maxScrollOffset: CGFloat = 0

    private let scrollStep: CGFloat = 240

    var body: some View {
        ScrollView {
            DetailSummaryText(media: media)
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentSize.height - geometry.containerSize.height)
        } action: { _, maxOffset in
            maxScrollOffset = maxOffset
        }
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand(perform: scroll)
    }

    private func scroll(_ direction: MoveCommandDirection) {
        switch direction {
        case .down:
            scrollOffset = min(scrollOffset + scrollStep, maxScrollOffset)
        case .up:
            scrollOffset = max(scrollOffset - scrollStep, 0)
        default:
            return
        }
        withAnimation(Motion.crossfade) {
            scrollPosition.scrollTo(y: scrollOffset)
        }
    }
}
