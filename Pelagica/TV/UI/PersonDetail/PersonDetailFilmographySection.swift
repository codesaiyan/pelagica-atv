//
//  PersonDetailFilmographySection.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct PersonDetailFilmographySection: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let model: PersonDetailModel

    @ViewBuilder
    var body: some View {
        if model.isLoadingFilmography || !model.filmography.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                Text(Strings.Item.filmography)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)

                PosterGrid(
                    items: model.isLoadingFilmography ? [] : model.filmography,
                    isLoadingMore: model.isLoadingFilmography,
                    prefetchThreshold: 7,
                    client: appState.client,
                    displayScale: displayScale,
                    onSelect: { navigationCoordinator.openItem($0) },
                    onDisplay: { _, _ in }
                )
            }
            .focusSection()
        }
    }
}
