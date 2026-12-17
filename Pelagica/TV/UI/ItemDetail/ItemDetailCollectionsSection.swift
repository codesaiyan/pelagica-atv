//
//  ItemDetailCollectionsSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailCollectionsSection: View {
    let collectionItems: [String: [BaseItemDto]]

    var body: some View {
        VStack(alignment: .leading, spacing: 60) {
            ForEach(collectionItems.sorted(by: { $0.key < $1.key }), id: \.key) { name, items in
                CollectionRow(name: name, items: items)
            }
        }
    }
}

private struct CollectionRow: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let name: String
    let items: [BaseItemDto]

    var body: some View {
        TVHomeShelfRow(
            title: name,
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
