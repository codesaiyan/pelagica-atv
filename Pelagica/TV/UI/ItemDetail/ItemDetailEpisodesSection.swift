//
//  ItemDetailEpisodesSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailEpisodesSection: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.displayScale) private var displayScale

    let seasons: [BaseItemDto]
    @Binding var selectedSeasonID: String?
    let episodes: [BaseItemDto]
    let seasonsNamespace: Namespace.ID
    let episodesNamespace: Namespace.ID
    /// Episode that gets focus and starts in view, when the page opens from that episode's card.
    var focusEpisodeID: String? = nil
    /// Episode that takes live focus once the row has drawn it, after the player closes.
    var pendingFocusEpisodeID: String? = nil
    /// Episode the page's Play button acts on. Its card carries the progress ring.
    var playTargetEpisodeID: String? = nil
    var onFocusHandled: () -> Void = {}
    let onPlayEpisode: (BaseItemDto) -> Void
    let onTogglePlayed: (BaseItemDto) -> Void
    let onSelectSeason: (String) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(Strings.Item.episodes)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 90)

            if seasons.count > 1 {
                seasonPicker
                    .focusScope(seasonsNamespace)
                    .focusSection()
            }

            TVEpisodeShelf(
                episodes: episodes,
                horizontalInset: 90,
                focusEpisodeID: focusEpisodeID,
                pendingFocusEpisodeID: pendingFocusEpisodeID,
                playTargetEpisodeID: playTargetEpisodeID,
                client: appState.client,
                displayScale: displayScale,
                onFocusHandled: onFocusHandled,
                onPlay: onPlayEpisode,
                onTogglePlayed: onTogglePlayed
            )
            .frame(height: TVEpisodeShelfMetrics.height)
            .focusScope(episodesNamespace)
            .focusSection()
        }
        .task(id: selectedSeasonID) {
            guard let selectedSeasonID else { return }
            await onSelectSeason(selectedSeasonID)
        }
    }

    private var seasonPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(seasons, id: \.id) { season in
                    Button {
                        selectedSeasonID = season.id
                    } label: {
                        Text(season.name ?? Strings.Settings.season)
                    }
                    .buttonStyle(SeasonPillButtonStyle(isSelected: season.id == selectedSeasonID))
                    .prefersDefaultFocus(season.id == (selectedSeasonID ?? seasons.first?.id), in: seasonsNamespace)
                }
            }
            .padding(.horizontal, 90)
        }
        .scrollClipDisabled()
    }
}

private struct SeasonPillButtonStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        SeasonPillBody(configuration: configuration, isSelected: isSelected)
    }

    private struct SeasonPillBody: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isSelected ? .black : .white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Capsule().fill(isSelected ? Color(white: 0.9) : Color.white.opacity(0.1)))
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: 100)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.05 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}
