//
//  ItemDetailSimilarSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailSimilarSection: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let items: [BaseItemDto]

    var body: some View {
        TVHomeShelfRow(
            title: Strings.Item.moreLikeThis,
            horizontalInset: 90,
            items: items,
            kind: .poster,
            detailText: { item in
                item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
            },
            titleFontSize: 34,
            showsSeeAll: false,
            focusRequest: 0,
            isFocusEnabled: true,
            client: appState.client,
            displayScale: displayScale,
            onFocus: { _ in },
            onSelect: { navigationCoordinator.openItem($0) },
            onSeeAll: {}
        )
        .focusSection()
    }
}
