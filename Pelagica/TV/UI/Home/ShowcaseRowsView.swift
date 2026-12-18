//
//  ShowcaseRowsView.swift
//  Pelagica
//
//  Showcase rows. In showcase mode one row is pinned near the bottom and
//  the next row peeks 96pt below it. In carousel mode the rows wait below the
//  hero and only the first row peeks under the paging dots.
//

import JellyfinAPI
import SwiftUI
import UIKit

struct ShowcaseRowsView: View {
    let rows: [HomeRow]
    /// True once the viewer has entered the rows from the hero.
    let isShowcase: Bool
    /// False while the top bar has focus, so Down cannot land in a row first.
    var isRowFocusEnabled = true
    var rowDisplayLimit = 10
    var rowFocus: HomeRowsFocusCoordinator? = nil
    /// Reports the card that took focus, so the hero can show its details.
    var onItemFocused: (BaseItemDto) -> Void = { _ in }
    /// Reports the active row's top in the rows' own space, so the hero can put
    /// its last line 40 pt above the row.
    var onRowTopChanged: (CGFloat) -> Void = { _ in }
    var onActiveRowChanged: (Int) -> Void = { _ in }
    /// Leading safe-area inset, so rows align with the hero copy.
    var leadingInset: CGFloat = 0

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @State private var activeRow = 0

    private static let headingHeight: CGFloat = 36
    private static let railPadding: CGFloat = 32
    private static let headingGap: CGFloat = 8
    private static let gap: CGFloat = PelagicaTheme.rowSpacing

    var body: some View {
        GeometryReader { proxy in
            let heights = rows.map(blockHeight)
            let activeTop = pinnedTop(for: activeRow, in: proxy.size.height, heights: heights)
            let topPadding = isShowcase
                ? pinnedTop(for: 0, in: proxy.size.height, heights: heights)
                : max(0, proxy.size.height - PelagicaTheme.heroRowOverlap)
            let bottomPadding = isShowcase
                ? PelagicaTheme.rowsBottomPeek + Self.gap
                : 60
            let targetOffset = isShowcase
                ? scrollOffset(
                    for: activeRow,
                    in: proxy.size.height,
                    heights: heights,
                    topPadding: topPadding
                )
                : 0

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: Self.gap) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        rowView(row, index: index)
                            .frame(
                                width: proxy.size.width,
                                height: heights.indices.contains(index) ? heights[index] : 0,
                                alignment: .bottomLeading
                            )
                    }
                }
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
                .frame(width: proxy.size.width, alignment: .topLeading)
                .background(RowScrollPositionView(targetY: targetOffset))
            }
            .scrollDisabled(true)
            .scrollClipDisabled()
            .frame(width: proxy.size.width, height: proxy.size.height)
            .mask {
                if isShowcase {
                    // The fade band ends above the active row's title, so a
                    // leaving row fades out and the title stays fully visible.
                    let fadeEnd = activeTop - PelagicaTheme.rowTitleLift
                    let fadeStart = fadeEnd - PelagicaTheme.rowMaskFade
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .clear, location: maskLocation(fadeStart, height: proxy.size.height)),
                            .init(color: .white, location: maskLocation(fadeEnd, height: proxy.size.height)),
                            .init(color: .white, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    Color.white
                }
            }
            .onChange(of: activeTop, initial: true) { _, top in
                onRowTopChanged(proxy.frame(in: .global).minY + top)
            }
        }
        // Full width so a focused card's bloom can spill into the side safe
        // areas without being cut by the mask.
        .ignoresSafeArea(edges: .horizontal)
        .onChange(of: rows.count) { _, count in
            if activeRow >= count { activeRow = max(0, count - 1) }
        }
        .onChange(of: activeRow, initial: true) { _, row in
            rowFocus?.activeRowIndex = row
            onActiveRowChanged(row)
        }
    }

    private func pinnedTop(for index: Int, in height: CGFloat, heights: [CGFloat]) -> CGFloat {
        guard heights.indices.contains(index) else { return 0 }
        return max(0, height - PelagicaTheme.rowsBottomPeek - Self.gap - heights[index])
    }

    private func scrollOffset(
        for index: Int,
        in height: CGFloat,
        heights: [CGFloat],
        topPadding: CGFloat
    ) -> CGFloat {
        guard heights.indices.contains(index) else { return 0 }
        let contentY = topPadding + heights.prefix(index).reduce(0) { $0 + $1 + Self.gap }
        return max(0, contentY - pinnedTop(for: index, in: height, heights: heights))
    }

    private func maskLocation(_ y: CGFloat, height: CGFloat) -> CGFloat {
        guard height > 0 else { return 0 }
        return min(max(y / height, 0), 1)
    }

    private func blockHeight(_ row: HomeRow) -> CGFloat {
        let cardHeight: CGFloat
        switch row.kind {
        case .poster:
            let items = Array(row.items.prefix(rowDisplayLimit))
            let hasSeeAll = seeAllRoute(for: row) != nil
            cardHeight = TVHomeShelfMetrics.contentHeight(
                items: items,
                kind: .poster,
                hasSeeAll: hasSeeAll
            )
        case .continueStyle:
            cardHeight = TVHomeShelfMetrics.contentHeight(
                items: row.items,
                kind: .landscape,
                hasSeeAll: false
            )
        }
        return Self.headingHeight + Self.headingGap + cardHeight + Self.railPadding
    }

    @ViewBuilder
    private func rowView(_ row: HomeRow, index: Int) -> some View {
        switch row.kind {
        case .poster(let detailText):
            let route = seeAllRoute(for: row)
            TVHomeShelfRow(
                title: row.title,
                horizontalInset: PelagicaTheme.screenInset + leadingInset,
                items: Array(row.items.prefix(rowDisplayLimit)),
                kind: .poster,
                detailText: detailText,
                titleFontSize: PelagicaTheme.rowHeadingSize,
                showsSeeAll: route != nil,
                focusRequest: 0,
                isFocusEnabled: isRowFocusEnabled,
                rowFocus: rowFocus,
                rowIndex: index,
                client: appState.client,
                displayScale: displayScale,
                onFocus: { focus($0, row: index) },
                onSelect: { navigationCoordinator.openItem($0) },
                onSeeAll: {
                    if let route {
                        navigationCoordinator.homePath.append(route)
                    }
                }
            )

        case .continueStyle:
            TVHomeShelfRow(
                title: row.title,
                horizontalInset: PelagicaTheme.screenInset + leadingInset,
                items: row.items,
                kind: .landscape,
                detailText: { _ in "" },
                titleFontSize: PelagicaTheme.rowHeadingSize,
                showsSeeAll: false,
                focusRequest: 0,
                isFocusEnabled: isRowFocusEnabled,
                rowFocus: rowFocus,
                rowIndex: index,
                client: appState.client,
                displayScale: displayScale,
                onFocus: { focus($0, row: index) },
                onSelect: { navigationCoordinator.openItem($0) },
                onSeeAll: {}
            )
        }
    }

    private func seeAllRoute(for row: HomeRow) -> HomeSeeAllRoute? {
        guard case .poster = row.kind,
              row.items.count > rowDisplayLimit,
              let libraryID = row.libraryID,
              let collectionType = row.collectionType
        else { return nil }
        return HomeSeeAllRoute(
            title: row.title,
            libraryID: libraryID,
            collectionType: collectionType.rawValue
        )
    }

    private func focus(_ item: BaseItemDto?, row: Int) {
        if row != activeRow {
            withAnimation(PelagicaTheme.rowAnimation) { activeRow = row }
        }
        if let item {
            onItemFocused(item)
        }
    }
}

/// Holds the rows scroll view at the offset that pins the active row, and
/// springs between rows. The destination is set at once; an additive spring
/// on the scroll layer moves the visible offset.
private struct RowScrollPositionView: UIViewRepresentable {
    let targetY: CGFloat

    func makeUIView(context: Context) -> PositionView {
        PositionView()
    }

    func updateUIView(_ view: PositionView, context: Context) {
        view.setTarget(targetY)
    }

    static func dismantleUIView(_ view: PositionView, coordinator: ()) {
        view.stop()
    }

    final class PositionView: UIView {
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var target: CGFloat = 0
        private var isBound = false
        private var isApplying = false
        private static let scrollKey = "pelagica.home.rowScroll"
        // Same timing as PelagicaTheme.rowAnimation: response 0.4 s, damping 1.
        private static let stiffness: CGFloat = 246.74
        private static let damping: CGFloat = 31.416

        override func didMoveToWindow() {
            super.didMoveToWindow()
            bind()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            bind()
        }

        func setTarget(_ y: CGFloat) {
            let changed = isBound && abs(target - y) > 0.5
            target = y
            apply(animated: changed)
        }

        func stop() {
            observation?.invalidate()
            observation = nil
            scrollView?.layer.removeAnimation(forKey: Self.scrollKey)
            scrollView = nil
            isBound = false
        }

        private func bind() {
            guard window != nil else {
                stop()
                return
            }
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    if scrollView !== scroll {
                        stop()
                        scrollView = scroll
                        scroll.isScrollEnabled = false
                        isBound = true
                        setOffset(scroll, to: target)
                        observation = scroll.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                            guard let self, !self.isApplying else { return }
                            self.holdOffset()
                        }
                    }
                    return
                }
                ancestor = view.superview
            }
        }

        private func apply(animated: Bool) {
            guard let scrollView, isBound else { return }
            guard animated, !UIAccessibility.isReduceMotionEnabled else {
                scrollView.layer.removeAnimation(forKey: Self.scrollKey)
                setOffset(scrollView, to: target)
                return
            }
            let from = scrollView.layer.presentation()?.bounds.origin.y ?? scrollView.contentOffset.y
            let distance = target - from
            scrollView.layer.removeAnimation(forKey: Self.scrollKey)
            setOffset(scrollView, to: target)
            guard abs(distance) > 0.5 else { return }
            let spring = CASpringAnimation(keyPath: "bounds.origin.y")
            spring.mass = 1
            spring.stiffness = Self.stiffness
            spring.damping = Self.damping
            spring.fromValue = -distance
            spring.toValue = 0
            spring.isAdditive = true
            spring.duration = spring.settlingDuration
            scrollView.layer.add(spring, forKey: Self.scrollKey)
        }

        /// The focus engine can scroll a focused card into view even with
        /// scrolling disabled, so put the committed offset back.
        private func holdOffset() {
            guard let scrollView, isBound else { return }
            let point = CGPoint(x: 0, y: target)
            guard abs(scrollView.contentOffset.y - point.y) > 0.5
                || scrollView.contentOffset.x != 0 else { return }
            setOffset(scrollView, to: target)
        }

        private func setOffset(_ scrollView: UIScrollView, to y: CGFloat) {
            isApplying = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            scrollView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            CATransaction.commit()
            isApplying = false
        }
    }
}
