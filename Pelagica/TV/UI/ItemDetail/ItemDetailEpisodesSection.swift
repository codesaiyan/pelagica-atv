//
//  ItemDetailEpisodesSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailEpisodesSection: View {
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
    @FocusState.Binding var focusedEpisodeID: String?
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

            episodesRow
                .focusScope(episodesNamespace)
                .focusSection()
        }
        .task(id: selectedSeasonID) {
            guard let selectedSeasonID else { return }
            await onSelectSeason(selectedSeasonID)
        }
    }

    /// Scrolls to the episode the page opened from, or the one that just played. A card that is not
    /// in the row yet (the season is still loading) is skipped.
    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard let focusEpisodeID, episodes.contains(where: { $0.id == focusEpisodeID }) else { return }
        proxy.scrollTo(focusEpisodeID, anchor: .center)
    }

    /// Moves the remote onto the episode that just played. A focus write to a card that is not
    /// drawn yet is lost, so the row scrolls the card in first and writes focus after that.
    private func writePendingFocus(_ proxy: ScrollViewProxy) {
        guard let id = pendingFocusEpisodeID, episodes.contains(where: { $0.id == id }) else { return }
        proxy.scrollTo(id, anchor: .center)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            focusedEpisodeID = id
            onFocusHandled()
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

    private var episodesRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 32) {
                    ForEach(episodes, id: \.id) { episode in
                        EpisodeCard(
                            episode: episode,
                            isDefaultFocus: episode.id == (focusEpisodeID ?? episodes.first?.id),
                            isPlayTarget: episode.id == playTargetEpisodeID,
                            focusNamespace: episodesNamespace,
                            focusedEpisodeID: $focusedEpisodeID,
                            onPlay: onPlayEpisode,
                            onTogglePlayed: onTogglePlayed
                        )
                    }
                }
                .padding(.horizontal, 90)
            }
            .scrollClipDisabled()
            .id(selectedSeasonID)
            .onChange(of: episodes.map(\.id), initial: true) { _, _ in
                scrollToFocus(proxy)
            }
            .onChange(of: focusEpisodeID) { _, _ in
                scrollToFocus(proxy)
            }
            .onChange(of: pendingFocusEpisodeID) { _, newValue in
                guard newValue != nil else { return }
                writePendingFocus(proxy)
            }
        }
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

private struct EpisodeCard: View {
    @EnvironmentObject private var appState: AppState
    let episode: BaseItemDto
    var isDefaultFocus = false
    /// Episode the page's Play button acts on: draws the progress ring.
    var isPlayTarget = false
    var focusNamespace: Namespace.ID
    @FocusState.Binding var focusedEpisodeID: String?
    var onPlay: (BaseItemDto) -> Void
    var onTogglePlayed: (BaseItemDto) -> Void

    private let cardWidth: CGFloat = 420
    private let cornerRadius: CGFloat = 12
    /// Room the ring needs around the artwork. Same offset as `pelagicaFocusRing`, reserved
    /// constantly so the card does not resize when the ring appears.
    private let ringMargin: CGFloat = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                onPlay(episode)
            } label: {
                thumbnail
                    .padding(ringMargin)
            }
            .buttonStyle(.card)
            .focused($focusedEpisodeID, equals: episode.id)
            .prefersDefaultFocus(isDefaultFocus, in: focusNamespace)
            .contextMenu {
                Button {
                    onTogglePlayed(episode)
                } label: {
                    if isPlayed {
                        Label(Strings.Item.markAsUnplayed, systemImage: "eye.slash")
                    } else {
                        Label(Strings.Item.markAsPlayed, systemImage: "eye")
                    }
                }            }

            VStack(alignment: .leading, spacing: 16) {
                Text(episodeTitle)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let overview = episode.overview, !overview.isEmpty {
                    Text(overview)
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(2)
                }

                metadataRow
            }
            .padding(.horizontal, ringMargin)
        }
        .frame(width: cardWidth, alignment: .leading)
    }

    private var isPlayed: Bool { episode.userData?.isPlayed ?? false }

    private var episodeTitle: String {
        let number = episode.indexNumber.map { "\($0). " } ?? ""
        return number + (episode.name ?? Strings.Common.noTitle)
    }

    private var thumbnailHeight: CGFloat { (cardWidth - 2 * ringMargin) * 9.0 / 16.0 }

    private var thumbnail: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.opacity(0.06)

            CachedAsyncImage(url: imageURL) { phase in
                ZStack {
                    SkeletonView()
                        .opacity(phase.image == nil && !isFailure(phase) ? 1 : 0)
                    fallbackIcon
                        .opacity(isFailure(phase) ? 1 : 0)
                    if let image = phase.image {
                        Color.clear.overlay {
                            image.resizable().scaledToFill()
                        }
                        .clipped()
                    }
                }
            }

            if let durationText {
                Text(durationText)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.7), in: Capsule())
                    .padding(10)
            }

            if let progress {
                VStack {
                    Spacer()
                    progressBar(progress)
                }
            }
        }
        .frame(width: cardWidth - 2 * ringMargin, height: thumbnailHeight)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay { ring }
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    /// Focus is read from the shared focus value, not the environment: a button label cannot see
    /// its own focus on tvOS. Focus takes the ring over from the progress mark.
    private var isFocused: Bool { focusedEpisodeID == episode.id }

    /// The focused card wears the same ring as the rest of the app. The card the Play button acts
    /// on keeps a ring of its own while it is not focused, so the page and the button agree.
    @ViewBuilder
    private var ring: some View {
        if isFocused {
            RoundedRectangle(cornerRadius: cornerRadius + ringMargin)
                .stroke(Color.white.opacity(0.6), lineWidth: 4.5)
                .padding(-ringMargin)
        } else if isPlayTarget {
            RoundedRectangle(cornerRadius: cornerRadius + ringMargin)
                .stroke(Color.accentColor, lineWidth: 3)
                .padding(-ringMargin)
        }
    }

    private func progressBar(_ progress: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Color.black.opacity(0.4)

                Color.white
                    .frame(width: proxy.size.width * (progress / 100))
            }
        }
        .frame(height: 5)
    }

    private var progress: Double? {
        let watched: Int = episode.userData?.playbackPositionTicks ?? 0
        let runtime: Int = episode.runTimeTicks ?? 0
        let hasPlayed: Bool = episode.userData?.isPlayed ?? false
        return hasPlayed && watched <= 0
        ? 100.0
        : runtime > 0
        ? (Double(watched) / Double(runtime)) * 100.0
        : 0.0
    }

    private var metadataRow: some View {
        HStack(spacing: 12) {
            if let season = episode.parentIndexNumber, let number = episode.indexNumber {
                Text(Strings.Item.seasonEpisode(season, number))
            }

            if let rating = episode.communityRating {
                HStack(spacing: 4) {
                    Image(systemName: "star")
                    Text(String(format: "%.1f", rating))
                }
            }

            if let airDate = episode.premiereDate {
                Text(airDate.formatted(date: .long, time: .omitted))
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(.white.opacity(0.7))
    }

    private var durationText: String? {
        guard let ticks = episode.runTimeTicks else { return nil }
        let minutes = Int(Double(ticks) / 600_000_000)
        return "\(minutes)m"
    }

    private var fallbackIcon: some View {
        Image(systemName: "film")
            .font(.system(size: 28))
            .foregroundStyle(.white.opacity(0.3))
    }

    private var imageURL: URL? {
        guard let id = episode.id, let client = appState.client else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(width: 840, height: 473, tag: episode.imageTags?["Primary"])
        )
        return client.url(with: request, queryAPIKey: true)
    }

    private func isFailure(_ phase: CachedImagePhase) -> Bool {
        if case .failure = phase { return true }
        return false
    }
}
