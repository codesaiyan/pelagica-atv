//
//  NavigationDestinations.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

extension View {
    /// Destinations every tab's navigation stack can reach.
    func pelagicaDestinations() -> some View {
        self
            .navigationDestination(for: ItemDetailRoute.self) { route in
                // An episode opens its series, with that episode in view. Every card and link
                // that opens an item lands here, so all of them follow the same rule.
                if route.item.type == .episode, let seriesID = route.item.seriesID {
                    ItemDetailView(
                        item: BaseItemDto(id: seriesID, name: route.item.seriesName),
                        focusEpisode: route.item
                    )
                } else {
                    ItemDetailView(item: route.item)
                }
            }
            .navigationDestination(for: PersonDetailRoute.self) { route in
                PersonDetailView(route: route)
            }
    }
}
