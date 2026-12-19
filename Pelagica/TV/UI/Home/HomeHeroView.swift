//
//  HomeHeroView.swift
//  Pelagica
//
//  The shared home hero: backdrop, copy, the Pelagica action pills and the
//  auto-advance indicator. Layout and mode changes follow Strimr; the pills,
//  copy style and backdrop follow Pelagica.
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI
import UIKit

enum HomeHeroMode {
    /// The hero fills the screen with the featured titles.
    case showcase
    /// Focus is in the rows and the hero follows the focused card.
    case browsing
}

enum HomeHeroButton: Hashable {
    case details
    case watchlist
    case next
    case leftGuard
    case rightGuard
}

// MARK: - Artwork URLs

/// Builds the hero artwork URLs so the views and the prefetcher use the same requests.
enum HomeHeroArtwork {
    static func backdropURL(for item: BaseItemDto?, client: JellyfinClient?) -> URL? {
        guard let item, let client else { return nil }
        return ItemImages.url(
            ItemImages.backdropLandscape(item),
            client: client,
            width: 1920,
            height: 1080
        )
    }

    static func logoURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        seriesItem: BaseItemDto? = nil
    ) -> URL? {
        guard let client else { return nil }
        let detailsItem = item.type == .episode ? (seriesItem ?? item) : item
        let sources = item.type == .episode ? [detailsItem, item] : [item]
        for source in sources {
            if let id = source.id, let tag = source.imageTags?["Logo"] {
                return ItemImages.url(
                    ItemImages.Source(itemID: id, type: .logo, tag: tag),
                    client: client,
                    width: 800
                )
            }
        }
        if let id = item.parentLogoItemID, let tag = item.parentLogoImageTag {
            return ItemImages.url(
                ItemImages.Source(itemID: id, type: .logo, tag: tag),
                client: client,
                width: 800
            )
        }
        return nil
    }

    static func prefetchRequests(for items: [BaseItemDto], client: JellyfinClient?) -> [ImageRequest] {
        items.flatMap { item in
            [
                backdropURL(for: item, client: client),
                logoURL(for: item, client: client)
            ]
            .compactMap { ArtworkImage.request(for: $0) }
        }
    }
}

// MARK: - Backdrop

/// Loads the backdrop the way Pelagica already does: one image, no crossfade layers.
struct HomeBackdropView: View {
    @EnvironmentObject private var appState: AppState
    let item: BaseItemDto?

    @State private var image: UIImage?

    private var url: URL? {
        HomeHeroArtwork.backdropURL(for: item, client: appState.client)
    }

    var body: some View {
        ZStack {
            Color.black
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task(id: url) {
            await load(url)
        }
    }

    @MainActor
    private func load(_ url: URL?) async {
        guard let url, let request = ArtworkImage.request(for: url) else {
            image = nil
            return
        }
        let task = ImagePipeline.shared.imageTask(with: request)
        task.priority = .high
        let loaded = await withTaskCancellationHandler {
            try? await task.image
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, let loaded, loaded !== image else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            image = loaded
        }
    }
}

/// One small cached cover image instead of two live gradient layers.
struct HomeHeroScrim: View {
    var body: some View {
        Group {
            if let cover = Self.cover {
                Image(decorative: cover, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.black.opacity(0.35)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @MainActor private static let cover: CGImage? = {
        let renderer = ImageRenderer(content: HomeHeroScrimCover())
        renderer.scale = 1
        return renderer.cgImage
    }()
}

private struct HomeHeroScrimCover: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black, .black.opacity(0.55), .clear],
                startPoint: .bottom,
                endPoint: .top
            )
            LinearGradient(
                colors: [.black.opacity(0.85), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .frame(width: 480, height: 270)
    }
}

// MARK: - Copy

struct HomeHeroDetailsView: View {
    @EnvironmentObject private var appState: AppState
    let item: BaseItemDto

    /// Showcase slides show the resume bar; the browsing hero does not.
    var showsProgress = false

    @State private var seriesItem: BaseItemDto?

    private var detailsItem: BaseItemDto {
        item.type == .episode ? (seriesItem ?? item) : item
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TitleLogoView(
                title: item.detailPrimaryLabel,
                logoURL: logoURL,
                maxSize: LayoutMetrics.heroLogoMaxSize
            )
            .frame(height: LayoutMetrics.heroLogoMaxSize.height, alignment: .bottomLeading)

            if let secondary = item.detailSecondaryLabel, item.type != .movie, item.type != .series {
                Text(secondary)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            }

            HStack(spacing: 24) {
                MediaFactsLine(facts: facts)
                ratingsLine
            }

            summary

            if showsProgress, let progress {
                HeroResumeProgress(progress: progress)
                    .frame(width: 360, height: 8)
                    .padding(.top, 8)
            }
        }
        .task(id: item.seriesID ?? item.id) {
            await loadSeriesIfNeeded()
        }
    }

    private var facts: DetailMediaFacts {
        var result = DetailFactsFormatter.facts(for: detailsItem)
        if item.type == .episode, let episode = item.detailEpisodeLabel, !result.tokens.contains(episode) {
            result.tokens.insert(episode, at: 0)
        }
        return result
    }

    @ViewBuilder
    private var ratingsLine: some View {
        if detailsItem.communityRating != nil || detailsItem.criticRating != nil {
            HStack(spacing: 16) {
                if let community = detailsItem.communityRating {
                    DetailRatingLabel(kind: .community(Double(community)))
                }
                if let critics = detailsItem.criticRating {
                    DetailRatingLabel(kind: .critics(Double(critics)))
                }
            }
            .font(.facts)
            .foregroundStyle(.textSecondary)
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let overview = item.overview, !overview.isEmpty {
            Text(overview)
                .font(.bodyText)
                .foregroundStyle(.textSecondary)
                .lineLimit(3)
                .frame(minHeight: summaryLineHeight * 3, alignment: .top)
        }
    }

    private var summaryLineHeight: CGFloat {
        UIFont.systemFont(ofSize: 26).lineHeight
    }

    private var progress: Double? {
        guard item.userData?.isPlayed != true,
              let position = item.userData?.playbackPositionTicks, position > 0,
              let runtime = item.runTimeTicks, runtime > 0
        else { return nil }
        return min(max(Double(position) / Double(runtime), 0), 1)
    }

    private var logoURL: URL? {
        HomeHeroArtwork.logoURL(
            for: item,
            client: appState.client,
            seriesItem: item.type == .episode ? seriesItem : nil
        )
    }

    @MainActor
    private func loadSeriesIfNeeded() async {
        guard
            item.type == .episode,
            let seriesID = item.seriesID,
            let client = appState.client,
            let userID = appState.currentUser?.id
        else {
            seriesItem = nil
            return
        }
        if seriesItem?.id == seriesID { return }
        let key = "\(appState.activeProfile?.serverURL.absoluteString ?? "")|\(userID)|\(seriesID)"
        if let cached = HomeHeroSeriesCache.items[key] {
            seriesItem = cached
            return
        }
        seriesItem = nil
        guard let fetched = try? await client.send(
            Paths.getItem(itemID: seriesID, userID: userID)
        ).value, !Task.isCancelled, item.seriesID == seriesID else { return }
        HomeHeroSeriesCache.items[key] = fetched
        seriesItem = fetched
    }
}

@MainActor
private enum HomeHeroSeriesCache {
    static var items: [String: BaseItemDto] = [:]
}

/// Strimr's showcase resume bar: a slim capsule track filling with progress.
private struct HeroResumeProgress: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule()
                    .fill(.white)
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
    }
}

// MARK: - Actions

struct HomeHeroActionsView: View {
    @ObservedObject var model: MediaBarModel
    let showFavoriteButton: Bool
    let itemCount: Int
    let currentIndex: Int
    let focusedButton: FocusState<HomeHeroButton?>.Binding
    let autoAdvanceStartedAt: Date?
    let onOpenDetails: () -> Void
    let onAdvance: () -> Void

    private var buttons: [HomeHeroButton] {
        var result: [HomeHeroButton] = [.details]
        if showFavoriteButton { result.append(.watchlist) }
        if itemCount > 1 { result.append(.next) }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 0) {
                focusGuard(.leftGuard)
                HStack(spacing: PelagicaTheme.heroPillSpacing) {
                    ForEach(buttons, id: \.self) { button in
                        buttonView(button)
                    }
                }
                focusGuard(.rightGuard)
            }
            .focusSection()

            if itemCount > 1 {
                HomeShowcasePageIndicator(
                    index: currentIndex,
                    count: itemCount,
                    autoAdvanceStartedAt: autoAdvanceStartedAt
                )
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func focusGuard(_ button: HomeHeroButton) -> some View {
        Color.clear
            .frame(width: 1, height: 1)
            .focusable(itemCount > 1)
            .focused(focusedButton, equals: button)
            .focusEffectDisabled()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func buttonView(_ button: HomeHeroButton) -> some View {
        switch button {
        case .details:
            heroPill(.details, action: onOpenDetails) {
                HStack(spacing: 16) {
                    Image(systemName: "info.circle")
                    Text(Strings.Home.details)
                }
            }

        case .watchlist:
            heroPill(.watchlist, isIconOnly: true, action: model.toggleFavorite) {
                Image(systemName: model.isFavorite ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel(Text(model.isFavorite ? "Remove from Watchlist" : "Add to Watchlist"))
            .disabled(model.isTogglingFavorite)

        case .next:
            heroPill(.next, isIconOnly: true, action: onAdvance) {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel(Text(Strings.Home.nextSlide))

        case .leftGuard, .rightGuard:
            EmptyView()
        }
    }

    private func heroPill<Content: View>(
        _ button: HomeHeroButton,
        isIconOnly: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Content
    ) -> some View {
        let selected = focusedButton.wrappedValue == button

        return label()
            .font(.body)
            .foregroundStyle(selected ? Color.black : Color.white)
            .lineLimit(1)
            .padding(.horizontal, isIconOnly ? 0 : PelagicaTheme.heroPillHorizontalPadding)
            .frame(minWidth: PelagicaTheme.heroPillHeight)
            .frame(height: PelagicaTheme.heroPillHeight)
            .background {
                ZStack {
                    Capsule()
                        .fill(Color.black.opacity(0.5))
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                    Capsule()
                        .fill(Color.white)
                        .opacity(selected ? 1 : 0)
                }
            }
            .clipShape(Capsule())
            .scaleEffect(selected ? PelagicaTheme.heroPillFocusScale : 1)
            .shadow(
                color: .black.opacity(selected ? (DeviceCapabilities.usesSolidEffects ? 0.20 : 0.30) : 0),
                radius: selected ? (DeviceCapabilities.usesSolidEffects ? 4 : 14) : 0,
                y: selected ? (DeviceCapabilities.usesSolidEffects ? 2 : 8) : 0
            )
            .animation(.easeOut(duration: 0.16), value: selected)
            .contentShape(Capsule())
            .focusable()
            .focused(focusedButton, equals: button)
            .focusEffectDisabled()
            .onTapGesture {
                action()
            }
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Page indicator

struct HomeShowcasePageIndicator: View {
    let index: Int
    let count: Int
    let autoAdvanceStartedAt: Date?

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0 ..< count, id: \.self) { page in
                if page == index {
                    AutoAdvanceProgressCapsule(startedAt: autoAdvanceStartedAt, interval: .seconds(8))
                        .frame(width: 48, height: 12)
                } else {
                    Circle()
                        .fill(.white.opacity(0.35))
                        .frame(width: 12, height: 12)
                }
            }
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityLabel(Text("Page \(index + 1) of \(count)"))
    }
}

private struct AutoAdvanceProgressCapsule: View {
    let startedAt: Date?
    let interval: Duration

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: startedAt == nil)) { context in
            Capsule()
                .fill(.white.opacity(0.3))
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(.white)
                            .frame(width: max(proxy.size.height, proxy.size.width * progress(at: context.date)))
                    }
                }
                .clipShape(Capsule())
        }
    }

    private func progress(at date: Date) -> CGFloat {
        guard let startedAt else { return 1 }
        let seconds = Double(interval.components.seconds) + Double(interval.components.attoseconds) / 1e18
        return min(max(date.timeIntervalSince(startedAt) / seconds, 0), 1)
    }
}
