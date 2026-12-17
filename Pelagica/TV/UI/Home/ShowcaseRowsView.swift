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

struct ShowcaseRowsView: View {
    let rows: [HomeRow]
    /// True once the viewer has entered the rows from the hero.
    let isShowcase: Bool
    var rowDisplayLimit = 10
    /// Bumped when the hero sends focus into the rows.
    var focusFirstToken = 0
    /// Bumped when the top bar sends focus into the active row.
    var focusActiveToken = 0
    /// Reports the card that took focus, so the hero can show its details.
    var onItemFocused: (BaseItemDto) -> Void = { _ in }
    /// Reports the active row's top in the rows' own space, so the hero can put
    /// its last line 40 pt above the row.
    var onRowTopChanged: (CGFloat) -> Void = { _ in }
    /// Up from the top row hands the screen back to the carousel.
    var onExit: () -> Void = {}
    /// Leading safe-area inset, so rows align with the hero copy.
    var leadingInset: CGFloat = 0

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @State private var activeRow = 0
    @State private var rowFocusRequests: [Int: Int] = [:]
    @State private var hasFocusedRow = false
    @FocusState private var exitBridgeFocused: Bool

    private static let headingHeight: CGFloat = 36
    private static let railPadding: CGFloat = 32
    private static let headingGap: CGFloat = 8
    private static let gap: CGFloat = PelagicaTheme.rowSpacing

    var body: some View {
        GeometryReader { proxy in
            let heights = rows.map(blockHeight)
            let positions = rowPositions(in: proxy.size.height, heights: heights)
            let activeTop = positions.indices.contains(activeRow) ? positions[activeRow] : 0

            ZStack(alignment: .topLeading) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    rowView(row, index: index)
                        .frame(
                            width: proxy.size.width,
                            height: heights.indices.contains(index) ? heights[index] : 0,
                            alignment: .bottomLeading
                        )
                        .offset(y: positions.indices.contains(index) ? positions[index] : proxy.size.height)
                        .zIndex(index == activeRow ? 2 : 1)
                }
            }
            // Fill the reader, so the mask spans the whole screen and an offset
            // row near the bottom is not cut off by the mask's own bounds.
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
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
            .animation(PelagicaTheme.rowAnimation, value: activeRow)
            .animation(PelagicaTheme.rowAnimation, value: isShowcase)
            // Rows take no focus until the hero sends the viewer down into them.
            .disabled(!isShowcase)
            .overlay(alignment: .topLeading) {
                // Only the first row hands focus back to the carousel. On later
                // rows, Up moves to the row above instead. Wait until a card is
                // focused, so the bridge cannot take the first focus on entry.
                if isShowcase, activeRow == 0, hasFocusedRow {
                    Button(action: onExit) {
                        Color.clear
                    }
                    .buttonStyle(.plain)
                    .focused($exitBridgeFocused)
                    .frame(width: proxy.size.width, height: 1)
                    .offset(y: max(0, activeTop - 2))
                    .accessibilityLabel(Text(Strings.Home.title))
                    .onChange(of: exitBridgeFocused) { _, focused in
                        if focused { onExit() }
                    }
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
        .onChange(of: focusActiveToken) { _, _ in
            requestFocus(row: activeRow)
        }
        .onChange(of: isShowcase) { _, show in
            if !show { hasFocusedRow = false }
        }
    }

    private func requestFocus(row: Int) {
        guard rows.indices.contains(row) else { return }
        rowFocusRequests[row, default: 0] += 1
    }

    private func focusRequest(for row: Int) -> Int {
        let activeRequest = rowFocusRequests[row] ?? 0
        return row == 0 ? focusFirstToken + activeRequest : activeRequest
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

    private func rowPositions(in height: CGFloat, heights: [CGFloat]) -> [CGFloat] {
        guard !heights.isEmpty else { return [] }
        var positions = [CGFloat](repeating: 0, count: heights.count)

        guard isShowcase else {
            // Carousel mode: the first row peeks under the hero's paging dots.
            positions[0] = height - PelagicaTheme.heroRowOverlap
            for index in 1..<heights.count {
                positions[index] = positions[index - 1] + heights[index - 1] + Self.gap
            }
            return positions
        }

        let index = min(max(activeRow, 0), heights.count - 1)
        let pinnedBottom = height - PelagicaTheme.rowsBottomPeek
        positions[index] = pinnedBottom - heights[index] - Self.gap

        if index + 1 < heights.count {
            for next in (index + 1)..<heights.count {
                positions[next] = positions[next - 1] + heights[next - 1] + Self.gap
            }
        }

        if index > 0 {
            for previous in stride(from: index - 1, through: 0, by: -1) {
                let tuck = previous == index - 1 ? PelagicaTheme.leavingRowTuck : 0
                positions[previous] = positions[previous + 1] - heights[previous] - Self.gap - tuck
            }
        }

        return positions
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
                focusRequest: focusRequest(for: index),
                isFocusEnabled: isShowcase,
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
                focusRequest: focusRequest(for: index),
                isFocusEnabled: isShowcase,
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
        hasFocusedRow = true
        if row != activeRow {
            withAnimation(PelagicaTheme.rowAnimation) { activeRow = row }
        }
        if let item {
            onItemFocused(item)
        }
    }
}
