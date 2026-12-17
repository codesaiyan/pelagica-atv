//
//  ItemDetailHeroSection.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct ItemDetailHeroSection: View {
    @EnvironmentObject private var appState: AppState

    let item: BaseItemDto
    /// How much of the screen the artwork takes.
    var height: CGFloat = 620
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

    /// The synopsis opens the full text in a box. It is a card of its own, so it carries a ring
    /// when the remote reaches it.
    @State private var isShowingOverview = false
    @FocusState private var isOverviewFocused: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            heroArtwork
            // A scrim under the text only, so the artwork above it stays at full strength.
            LinearGradient(
                colors: [.black.opacity(0.5), .clear],
                startPoint: .bottom,
                endPoint: .top
            )
            .frame(height: height * 0.45)
            .frame(maxHeight: .infinity, alignment: .bottom)
            heroContent
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .sheet(isPresented: $isShowingOverview) {
            ItemOverviewSheet(title: item.name, text: item.overview ?? "")
        }
        // The page opens with the remote on Play, whatever else the hero holds.
        .task {
            try? await Task.sleep(for: .milliseconds(80))
            isPlayButtonFocused.wrappedValue = true
        }
    }

    // MARK: - Backdrop

    /// The artwork fades into the page's own gradient at the bottom, so there is no hard edge
    /// and the text below it sits on the colour the page already carries.
    private var heroArtwork: some View {
        Color.clear
            .overlay {
                LazyImage(request: ArtworkImage.request(for: backdropURL)) { state in
                    if let image = state.image {
                        image.resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    }
                }
            }
            .overlay(Color.black.opacity(0.2))
            // The artwork holds at full strength behind the whole text block, and starts to fade
            // only under the buttons, so the gradient takes over after the last control.
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .white, location: 0),
                        .init(color: .white, location: 0.86),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }

    private var heroContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            titleBlock
            detailBadgesRow
            genresText
            overviewText
            buttonsRow
        }
        .frame(maxWidth: 880, alignment: .leading)
        .padding(.horizontal, 90)
        .padding(.bottom, 20)
    }

    // MARK: - Title

    @ViewBuilder
    private var titleBlock: some View {
        if let logoURL {
            LazyImage(request: ArtworkImage.request(for: logoURL)) { state in
                if let image = state.image {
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
            Button { isShowingOverview = true } label: {
                Text(overview)
                    .font(.system(size: 22))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(isOverviewFocused ? 0.12 : 0))
                    )
                    .overlay { MediaFocusRing(cornerRadius: 12, isFocused: isOverviewFocused) }
            }
            .buttonStyle(.plain)
            .focused($isOverviewFocused)
            .frame(maxWidth: 760, alignment: .leading)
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

    private var backdropURL: URL? {
        ItemArtwork.backdropURL(for: item, client: appState.client)
    }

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

/// The whole synopsis, in a box over the page. Menu closes it.
struct ItemOverviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String?
    let text: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(title ?? Strings.Item.overview)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)

                Text(text)
                    .font(.system(size: 24))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(60)
        }
        .frame(maxWidth: 1100)
        .background(Color.black.opacity(0.3))
        .onExitCommand { dismiss() }
    }
}

/// The page behind a detail screen: four soft radial glows, one per corner of the artwork, taken
/// from the artwork's own colours. Strimr paints its detail page this way, so the page carries the
/// title's palette and the hero can fade into it instead of into black.
struct ItemDetailBackdrop: View {
    @EnvironmentObject private var appState: AppState
    let item: BaseItemDto

    @State private var colors: [Color] = []

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black

                radialGlow(colors.indices.contains(0) ? colors[0] : nil, unitPoint: .topLeading, size: proxy.size)
                radialGlow(colors.indices.contains(1) ? colors[1] : nil, unitPoint: .topTrailing, size: proxy.size)
                radialGlow(colors.indices.contains(2) ? colors[2] : nil, unitPoint: .bottomTrailing, size: proxy.size)
                radialGlow(colors.indices.contains(3) ? colors[3] : nil, unitPoint: .bottomLeading, size: proxy.size)
            }
        }
        .ignoresSafeArea()
        .task(id: sampledURL) { await sampleColors() }
    }

    @ViewBuilder
    private func radialGlow(_ color: Color?, unitPoint: UnitPoint, size: CGSize) -> some View {
        if let color {
            RadialGradient(
                gradient: Gradient(colors: [color, .clear]),
                center: unitPoint,
                startRadius: 0,
                endRadius: max(size.width, size.height) * 0.75
            )
        }
    }

    /// The four corners are read from a small copy of the artwork, then dimmed, so white text
    /// over them still reads.
    private func sampleColors() async {
        guard colors.isEmpty, let url = sampledURL else { return }
        guard let request = ArtworkImage.request(for: url) else { return }
        guard let image = try? await ImagePipeline.shared.image(for: request) else { return }
        let corners = await ArtworkCorners.colors(of: image)
        guard corners.count == 4, !Task.isCancelled else { return }
        colors = corners.map { Color(uiColor: $0).opacity(0.65) }
    }

    private var sampledURL: URL? {
        guard let itemURL = ItemArtwork.backdropURL(for: item, client: appState.client) else { return nil }
        guard var components = URLComponents(url: itemURL, resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = (components.queryItems ?? [])
            .filter { $0.name != "fillWidth" && $0.name != "fillHeight" }
        components.queryItems?.append(URLQueryItem(name: "fillWidth", value: "320"))
        components.queryItems?.append(URLQueryItem(name: "fillHeight", value: "180"))
        return components.url
    }
}

/// One place for the artwork a detail page asks for: the item's own first backdrop, else the one
/// its parent carries (an episode on a series), else its primary image, so a title without fanart
/// is not black.
enum ItemArtwork {
    static func backdropURL(for item: BaseItemDto, client: JellyfinClient?) -> URL? {
        guard let client else { return nil }
        if let id = item.id, let tag = item.backdropImageTags?.first {
            return url(itemID: id, type: ImageType.backdrop.rawValue, tag: tag, client: client)
        }
        if let id = item.parentBackdropItemID, let tag = item.parentBackdropImageTags?.first {
            return url(itemID: id, type: ImageType.backdrop.rawValue, tag: tag, client: client)
        }
        if let id = item.id, let tag = item.imageTags?["Primary"] {
            return url(itemID: id, type: ImageType.primary.rawValue, tag: tag, client: client)
        }
        return nil
    }

    private static func url(itemID: String, type: String, tag: String, client: JellyfinClient) -> URL? {
        let request = Paths.getItemImage(
            itemID: itemID,
            imageType: type,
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
