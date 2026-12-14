//
//  ItemDetailHeroSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailHeroSection: View {
    @EnvironmentObject private var appState: AppState

    let item: BaseItemDto
    let isFavorite: Bool
    let isTogglingFavorite: Bool
    let isPlayed: Bool
    let isTogglingPlayed: Bool
    let playLabel: String
    /// 0…1 progress into the item the Play button starts. Fills that part of the button.
    var playProgress: Double? = nil
    /// Time left on the item, shown small next to the Play label.
    var playSubtitle: String? = nil
    /// Set when the item can have more than one file. Shows the version button.
    var showsVersionButton = false
    var onShowVersions: () -> Void = {}
    let namespace: Namespace.ID
    var isPlayButtonFocused: FocusState<Bool>.Binding
    let onPlay: () -> Void
    let onToggleFavorite: () -> Void
    let onTogglePlayed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            titleBlock
            detailBadgesRow
            genresText
            overviewText
            buttonsRow
        }
        .frame(maxWidth: 1200, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Pushed down the screen, so the artwork reads above the title and clear of the tab bar.
        .padding(.top, 330)
        .padding(.bottom, 30)
        .padding(.horizontal, 90)
    }

    // MARK: - Backdrop

    // MARK: - Title

    @ViewBuilder
    private var titleBlock: some View {
        if let logoURL {
            CachedAsyncImage(url: logoURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else {
                    titleText
                }
            }
            .frame(maxWidth: 300, maxHeight: 80, alignment: .leading)
        } else {
            titleText
        }
    }

    private var titleText: some View {
        Text(item.name ?? Strings.Common.noTitle)
            .font(.system(size: 36, weight: .bold))
            .foregroundStyle(.white)
    }

    // MARK: - Detail Badges

    private var detailBadgesRow: some View {
        let badges = DetailBadges.defaultBadges.compactMap { DetailBadges.value(for: item, type: $0) }

        return Group {
            if !badges.isEmpty {
                HStack(spacing: 20) {
                    ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                        detailBadge(badge)
                    }
                }
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white)
            }
        }
    }

    private func detailBadge(_ badge: DetailBadgeValue) -> some View {
        HStack(spacing: 6) {
            if let icon = badge.icon {
                Image(systemName: icon == .star ? "star" : "medal")
            }
            Text(badge.text)
        }
        
    }

    @ViewBuilder
    private var genresText: some View {
        if let genres = item.genres, !genres.isEmpty {
            Text(genres.joined(separator: " ⋅ "))
                .font(.system(size: 22))
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    @ViewBuilder
    private var overviewText: some View {
        if let overview = item.overview, !overview.isEmpty {
            Text(overview)
                .font(.system(size: 22))
                .foregroundStyle(.white)
                .lineLimit(3)
        }
    }

    // MARK: - Actions

    private var buttonsRow: some View {
        FlowLayout(horizontalSpacing: 20, verticalSpacing: 20) {
            Button(action: onPlay) {
                Label {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(playLabel)
                        if let playSubtitle, !playSubtitle.isEmpty {
                            Text(playSubtitle)
                                .font(.system(size: 18))
                                .monospacedDigit()
                                .opacity(0.75)
                        }
                    }
                } icon: {
                    Image(systemName: "play.fill")
                }
            }
            .buttonStyle(DetailActionButtonStyle(emphasis: .primary, progress: playProgress))
            .prefersDefaultFocus(true, in: namespace)
            .focused(isPlayButtonFocused)

            if showsVersionButton {
                Button(action: onShowVersions) {
                    Label(Strings.Item.versions, systemImage: "film.stack")
                }
                .buttonStyle(DetailActionButtonStyle(emphasis: .secondary))
            }

            if showsFavoriteButton {
                Button(action: onToggleFavorite) {
                    Label(isFavorite ? Strings.Item.unfavorite : Strings.Item.favorite, systemImage: isFavorite ? "heart.fill" : "heart")
                }
                .buttonStyle(DetailActionButtonStyle(emphasis: .secondary))
                .disabled(isTogglingFavorite)
            }

            if showsPlayedButton {
                Button(action: onTogglePlayed) {
                    Label(isPlayed ? Strings.Item.markAsUnplayed : Strings.Item.markAsPlayed, systemImage: isPlayed ? "checkmark.circle.fill" : "circle")
                        
                }
                .buttonStyle(DetailActionButtonStyle(emphasis: .secondary))
                .disabled(isTogglingPlayed)
            }
        }
        .padding(.top, 10)
    }

    private var isMovieOrSeries: Bool {
        item.type == .movie || item.type == .series
    }

    private var showsFavoriteButton: Bool {
        isMovieOrSeries || item.type == .boxSet
    }

    private var showsPlayedButton: Bool {
        isMovieOrSeries
    }

    // MARK: - Images

    private var logoURL: URL? {
        guard let id = item.id, let client = appState.client, let tag = item.imageTags?["Logo"] else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.logo.rawValue,
            parameters: .init(fillWidth: 800, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
}

/// The artwork behind a detail page. It fills the whole page and stays put while the content
/// scrolls over it, so the page reads as one screen instead of an image strip on black.
struct ItemDetailBackdrop: View {
    @EnvironmentObject private var appState: AppState
    let item: BaseItemDto

    var body: some View {
        Color.black
            .overlay {
                CachedAsyncImage(url: backdropURL) { phase in
                    if let image = phase.image {
                        image.resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    }
                }
            }
            .overlay { scrim }
            .ignoresSafeArea()
    }

    /// Dark enough under the text to read, clear at the top and right where the artwork shows.
    private var scrim: some View {
        ZStack {
            LinearGradient(
                colors: [.black, .black.opacity(0.75), .black.opacity(0.15)],
                startPoint: .bottom,
                endPoint: .top
            )
            LinearGradient(
                colors: [.black.opacity(0.8), .black.opacity(0.2), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    /// The item's own first backdrop, else the one its parent carries (an episode on a series),
    /// else its primary image, so a title without fanart is not black.
    private var backdropURL: URL? {
        guard let client = appState.client else { return nil }
        if let id = item.id, let tag = item.backdropImageTags?.first {
            return backdropURL(itemID: id, tag: tag)
        }
        if let id = item.parentBackdropItemID, let tag = item.parentBackdropImageTags?.first {
            return backdropURL(itemID: id, tag: tag)
        }
        if let id = item.id, let tag = item.imageTags?["Primary"] {
            let request = Paths.getItemImage(
                itemID: id,
                imageType: ImageType.primary.rawValue,
                parameters: .init(fillWidth: 1920, fillHeight: 1080, tag: tag)
            )
            return client.url(with: request, queryAPIKey: true)
        }
        return nil
    }

    private func backdropURL(itemID: String, tag: String) -> URL? {
        guard let client = appState.client else { return nil }
        let request = Paths.getItemImage(
            itemID: itemID,
            imageType: ImageType.backdrop.rawValue,
            parameters: .init(fillWidth: 1920, fillHeight: 1080, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
}

struct DetailActionButtonStyle: ButtonStyle {
    var emphasis: PelagicaButtonEmphasis
    /// 0…1 progress, drawn as the filled part of the pill from the leading edge.
    var progress: Double? = nil

    func makeBody(configuration: Configuration) -> some View {
        DetailActionButtonBody(configuration: configuration, emphasis: emphasis, progress: progress)
    }

    private struct DetailActionButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let emphasis: PelagicaButtonEmphasis
        let progress: Double?
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        private let cornerRadius: CGFloat = 16

        var body: some View {
            configuration.label
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(foreground)
                .padding(.horizontal, 28)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(fill)
                        .overlay(alignment: .leading) {
                            if let progress, progress > 0, isEnabled {
                                watchedPortion(progress)
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(Color.white.opacity(isEnabled ? 0 : 0.15), lineWidth: 1.5)
                        )
                )
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.03 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
                .animation(.easeOut(duration: 0.2), value: isEnabled)
        }

        private var foreground: Color {
            guard isEnabled else { return .white.opacity(0.35) }
            return emphasis == .primary ? .black : .white
        }

        private var fill: Color {
            guard isEnabled else { return .white.opacity(0.05) }
            return emphasis == .primary ? Color(white: 0.9) : .white.opacity(0.12)
        }

        /// The watched part of the pill, at full strength so the button stays one hue at two
        /// levels. The label is dark on both, so it never crosses a colour.
        private func watchedPortion(_ progress: Double) -> some View {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.white)
                    .frame(width: geo.size.width * min(1, max(0, progress)))
            }
        }
    }
}
