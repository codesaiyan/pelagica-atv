//
//  ItemDetailBody.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct ItemDetailBody: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator

    let model: ItemDetailModel
    let heroMedia: BaseItemDto
    let showsEpisodes: Bool
    let rootLogoURL: URL?
    @Binding var expandedSummaryMedia: BaseItemDto?
    var isPlayButtonFocused: FocusState<Bool>.Binding
    let onEpisodeFocus: (BaseItemDto) -> Void
    let onSeasonFocus: () -> Void

    var body: some View {
        ZStack {
            MediaHeroBackgroundView(item: heroMedia, client: appState.client)

            ScrollView {
                VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                    MediaHeroContentView(
                        media: heroMedia,
                        title: heroMedia.detailPrimaryLabel,
                        logoURL: DetailArtwork.logoURL(
                            for: heroMedia,
                            client: appState.client,
                            fallback: rootLogoURL
                        ),
                        facts: DetailFactsFormatter.facts(for: heroMedia),
                        badges: model.heroBadges(for: heroMedia),
                        onExpandSummary: { expandedSummaryMedia = $0 },
                        // A series previews its seasons and episodes, which fill different lines.
                        reservedLines: showsEpisodes ? [.secondaryLabel, .facts, .summary] : []
                    )
                    .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in width * 0.60 }

                    ItemDetailActionButtonsRow(model: model, isPlayButtonFocused: isPlayButtonFocused)

                    DetailTrackPickers(model: model)

                    if showsEpisodes {
                        ItemDetailEpisodesSection(
                            model: model,
                            client: appState.client,
                            onEpisodePlay: { episode in
                                model.startPlayback(for: episode)
                            },
                            onEpisodePlayFromStart: { episode in
                                model.startPlayback(for: episode, fromStart: true)
                            },
                            onEpisodeFocus: onEpisodeFocus,
                            onSeasonFocus: { _ in
                                onSeasonFocus()
                            },
                            onSeasonBlur: { _ in },
                            onShowDetails: { episode in
                                navigationCoordinator.openItem(episode)
                            }
                        )
                    }

                    DetailCastSection(
                        cast: model.cast,
                        isLoading: model.isLoading
                    ) { member in
                        guard let personID = member.personID else { return }
                        navigationCoordinator.openPerson(id: personID, name: member.name)
                    }

                    DetailRelatedHubsSection(
                        items: model.similarItems,
                        isLoading: model.isLoadingRelatedHubs,
                        errorMessage: model.relatedHubsErrorMessage,
                        client: appState.client
                    ) { item in
                        navigationCoordinator.openItem(item)
                    }
                }
            }
            .defaultFocus(isPlayButtonFocused, true)
        }
    }
}
