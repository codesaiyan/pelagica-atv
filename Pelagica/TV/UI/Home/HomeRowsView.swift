//
//  HomeRowsView.swift
//  Pelagica
//
//  SwiftUI home rows with Strimr's native scrolling and row snapping.
//  Card sizes, focus ring and row data stay Pelagica's.
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

private let homeCardFocusRing = Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255)

struct HomeRowsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(HomeFocusModel.self) private var focusModel
    @Environment(\.displayScale) private var displayScale
    @State private var focusPrefetcher = ImagePrefetcher(destination: .memoryCache)

    let rows: [HomeRow]
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let rowSnapping: RowSnapping

    private let rowDisplayLimit = 10

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                ForEach(rows) { row in
                    rowView(row)
                        .snappingRow(row.id, in: rowSnapping)
                }
            }
            .rowSnappingContent()

            // Room below the last row, so it can scroll up to the top too.
            Color.clear
                .containerRelativeFrame(.vertical)
        }
        .scrollIndicators(.hidden)
        .snapsToRows(rowSnapping)
    }

    @ViewBuilder
    private func rowView(_ row: HomeRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !row.title.isEmpty {
                Text(row.title)
                    .font(.system(size: PelagicaTheme.rowHeadingSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.leading, leadingInset)
                    .padding(.trailing, trailingInset)
            }

            switch row.kind {
            case .poster:
                let route = seeAllRoute(for: row)
                rail {
                    ForEach(Array(row.items.prefix(rowDisplayLimit).enumerated()), id: \.offset) { _, item in
                        PosterCard(
                            item: item,
                            client: appState.client,
                            displayScale: displayScale,
                            onFocus: { handleFocus($0) },
                            onSelect: { navigationCoordinator.openItem($0) }
                        )
                    }
                    if let route {
                        SeeAllCard {
                            navigationCoordinator.homePath.append(route)
                        }
                    }
                }

            case .continueStyle:
                rail {
                    ForEach(Array(row.items.enumerated()), id: \.offset) { _, item in
                        HomeLandscapeCard(
                            item: item,
                            client: appState.client,
                            displayScale: displayScale,
                            onFocus: { handleFocus($0) },
                            onSelect: { navigationCoordinator.openItem($0) }
                        )
                    }
                }
            }
        }
    }

    private func handleFocus(_ item: BaseItemDto) {
        prefetchHeroArtwork(for: item)
        focusModel.focus(item)
    }

    private func prefetchHeroArtwork(for item: BaseItemDto) {
        let requests = HomeHeroArtwork.prefetchRequests(for: [item], client: appState.client)
        focusPrefetcher.stopPrefetching()
        guard !requests.isEmpty else { return }
        focusPrefetcher.priority = .high
        focusPrefetcher.startPrefetching(with: requests)
    }

    private func rail<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                content()
            }
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .padding(.vertical, 12)
        }
        .scrollClipDisabled()
        .focusSection()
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
}

// MARK: - Cards

struct PosterCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
            artwork
            labels
        }
        .frame(width: width, alignment: .leading)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onTapGesture {
            onSelect(item)
        }
        .onChange(of: isFocused) { _, focused in
            if focused { onFocus(item) }
        }
    }

    /// Captions follow Strimr's card labels: title, episode or time left, then
    /// episode number with the time left.
    private var labels: some View {
        let remainingTime = item.detailRemainingTimeText
        let remainingLine: CaptionLine? = remainingTime == nil
            ? nil
            : (item.type == .episode ? .tertiary : .secondary)
        let secondary = secondaryLabel(remainingTime: remainingLine == .secondary ? remainingTime : nil)
        let tertiary = tertiaryLabel(remainingTime: remainingLine == .tertiary ? remainingTime : nil)
        return VStack(alignment: .leading, spacing: 4) {
            Text(item.detailPrimaryLabel)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
            Text(secondary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLine == .secondary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
            Text(tertiary ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLine == .tertiary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
        }
        // Follows the bottom edge of the focused artwork so the lifted card does not cover its caption.
        .offset(y: isFocused && !reduceMotion ? height * 0.025 : 0)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private enum CaptionLine {
        case secondary
        case tertiary
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }

    private func secondaryLabel(remainingTime: String?) -> String? {
        let year = item.productionYear.map(String.init)
        switch item.type {
        case .episode:
            return item.name
        case .season:
            return item.name ?? year
        case .series, .movie:
            return remainingTime ?? year
        default:
            if item.detailIsClip { return remainingTime }
            return remainingTime ?? year
        }
    }

    private func tertiaryLabel(remainingTime: String?) -> String? {
        guard item.type == .episode else { return nil }
        let parts = [item.detailEpisodeLabel, remainingTime].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var artwork: some View {
        ZStack {
            if let url = imageURL, let request = ArtworkImage.request(for: url) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
            } else {
                Color.white.opacity(0.06)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                .strokeBorder(homeCardFocusRing, lineWidth: 5)
                .opacity(isFocused ? 1 : 0)
        }
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private var imageURL: URL? {
        guard let client else { return nil }
        return ArtworkURL.card(
            for: item,
            client: client,
            pixelWidth: Int((width * displayScale).rounded()),
            pixelHeight: Int((height * displayScale).rounded())
        )
    }
}

private struct HomeLandscapeCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void

    @FocusState private var isFocused: Bool

    private var width: CGFloat { PelagicaTheme.continueWatchingWidth }
    private var height: CGFloat { width / PelagicaTheme.landscapeAspectRatio }
    private var progress: CGFloat? {
        guard
            let runtime = item.runTimeTicks, runtime > 0,
            let position = item.userData?.playbackPositionTicks
        else { return nil }
        return min(max(CGFloat(position) / CGFloat(runtime), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
            artwork
            labels
        }
        .frame(width: width, alignment: .leading)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onTapGesture {
            onSelect(item)
        }
        .onChange(of: isFocused) { _, focused in
            if focused { onFocus(item) }
        }
    }

    private var artwork: some View {
        ZStack {
            if let url = imageURL, let request = ArtworkImage.request(for: url) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
            } else {
                Color.white.opacity(0.06)
            }

            if let progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Color.black.opacity(0.4)
                        Color.white
                            .frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.landscapeCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: PelagicaTheme.landscapeCornerRadius, style: .continuous)
                .strokeBorder(homeCardFocusRing, lineWidth: 5)
                .opacity(isFocused ? 1 : 0)
        }
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    /// Captions follow Strimr's card labels: title, episode or time left, then
    /// episode number with the time left.
    private var labels: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(primaryLabel)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(1)
            Text(secondaryLabel ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLineIsSecondary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
            Text(tertiaryLabel ?? "")
                .font(.cardMetadata)
                .foregroundStyle(remainingLineIsTertiary ? .textTertiary : .textSecondary)
                .opacity(metadataOpacity)
                .lineLimit(1)
        }
    }

    private var primaryLabel: String {
        item.detailPrimaryLabel
    }

    private var secondaryLabel: String? {
        if item.type == .episode {
            return item.name
        }
        return remainingTimeText ?? item.productionYear.map(String.init)
    }

    private var tertiaryLabel: String? {
        guard item.type == .episode else { return nil }
        let parts = [item.detailEpisodeLabel, remainingTimeText].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var remainingTimeText: String? {
        let position = item.userData?.playbackPositionTicks ?? 0
        return RemainingTimeFormatter.text(
            duration: item.detailRunTimeSeconds,
            viewOffset: position > 0 ? Double(position) / 10_000_000 : nil
        )
    }

    private var remainingLineIsSecondary: Bool {
        remainingTimeText != nil && item.type != .episode
    }

    private var remainingLineIsTertiary: Bool {
        remainingTimeText != nil && item.type == .episode
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }

    private var imageURL: URL? {
        guard let client else { return nil }
        let pixelWidth = Int((width * displayScale).rounded())
        let pixelHeight = Int((height * displayScale).rounded())
        return ItemImages.url(
            ItemImages.backdropLandscape(item),
            client: client,
            width: pixelWidth,
            height: pixelHeight
        )
    }
}

struct SeeAllCard: View {
    let action: () -> Void
    @FocusState private var isFocused: Bool

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                .fill(Color.white.opacity(0.06))
            Image(systemName: "chevron.right.2")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: width, height: height)
        .overlay {
            RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                .strokeBorder(homeCardFocusRing, lineWidth: 5)
                .opacity(isFocused ? 1 : 0)
        }
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onTapGesture(perform: action)
        .accessibilityLabel(Text("See All"))
    }
}
