//
//  HeroCarouselView.swift
//  Pelagica
//
//  The hero carousel: a full-screen backdrop with the title logo, one
//  metadata line, a three-line synopsis and smoked action pills. It advances on
//  its own, pages with the remote, and pauses while the viewer is in the rows.
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI
import UIKit

struct HeroCarouselView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator

    let items: [BaseItemDto]
    let showFavoriteButton: Bool
    /// A hero button took focus, so the showcase can hand the screen back.
    var onFocused: () -> Void = {}
    /// Down from the pills enters the rows and the showcase.
    var onEnterShowcase: () -> Void = {}
    /// Bumped when the rows hand the screen back, so Play takes focus again.
    var focusPlayToken = 0
    /// Bumped when Down is pressed in the top bar, so the action row takes focus.
    var focusEntryToken = 0
    /// False while the rows own the screen, so auto-advance pauses.
    var isActive = true
    /// Leading safe-area inset, so the copy aligns with the rows.
    var leadingInset: CGFloat = 0

    private static let slideDuration: Double = 8
    /// Auto-advance resumes this long after the last remote input.
    private static let resumeAfterIdle: Double = 2.5

    @State private var index = 0
    @State private var progress: CGFloat = 0
    @State private var dwellStart = Date()
    /// Set while auto-advance is paused, by input or by the rows.
    @State private var pausedAt: Date?
    /// Bumped on every pause and resume, so the slide timer restarts.
    @State private var runEpoch = 0
    @State private var resumeWork: Task<Void, Never>?
    @State private var backdropImage: UIImage?
    @State private var previousBackdropImage: UIImage?
    @State private var backdropFade: Double = 1
    @State private var didRequestInitialFocus = false
    @StateObject private var model = MediaBarModel()

    private enum HeroButton: Hashable {
        case play, watchlist, moreInfo, next
        case leftGuard, rightGuard
    }

    @Namespace private var namespace
    @FocusState private var focusedButton: HeroButton?
    /// The pill focus returns to on re-entry, 
    @State private var lastButton: HeroButton = .play

    private var currentItem: BaseItemDto? {
        items.indices.contains(index) ? items[index] : nil
    }

    private var buttons: [HeroButton] {
        var result: [HeroButton] = [.play]
        if showFavoriteButton { result.append(.watchlist) }
        result.append(.moreInfo)
        if items.count > 1 { result.append(.next) }
        return result
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            backdrop
            scrim

            VStack(alignment: .leading, spacing: PelagicaTheme.heroColumnSpacing) {
                titleBlock
                metadataRow
                overviewText
                // Hero layout: the ratings row fills a
                // 36 pt box, and the pills get 12 pt column spacing plus 16 pt more.
                HeroRatingsRow(item: currentItem)
                    .frame(height: PelagicaTheme.heroRatingsHeight, alignment: .leading)
                buttonRow
                    .padding(.top, PelagicaTheme.heroPillsTopPadding)
                // Paging dots: centered across the screen, 12 + 10 pt below
                // the pills, then dropped 40 pt more by offset.
                pagingDots
                    .padding(.top, PelagicaTheme.heroPagingDotsTopPadding)
                    .offset(y: PelagicaTheme.heroPagingDotsDrop)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, PelagicaTheme.screenInset + leadingInset)
            .padding(.trailing, PelagicaTheme.screenInset + leadingInset)
            .padding(.bottom, PelagicaTheme.heroBottomInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .ignoresSafeArea()
        .defaultFocus($focusedButton, .play)
        .task(id: currentItem?.id) {
            model.bind(appState: appState)
            await model.show(currentItem)
            if !didRequestInitialFocus {
                // On load, keep default focus on Play, not the Home tab.
                didRequestInitialFocus = true
                focusedButton = .play
            }
        }
        .onChange(of: focusedButton) { _, button in
            switch button {
            case .leftGuard:
                // A swipe left leaves Play, so go to the previous slide.
                goBack()
                focusedButton = .play
            case .rightGuard:
                // A swipe right leaves Next, so go to the next slide.
                advance()
                focusedButton = buttons.last
            case let button?:
                lastButton = button
                noteInteraction()
                onFocused()
            case nil:
                break
            }
        }
        .onChange(of: focusPlayToken) { _, _ in
            focusedButton = .play
        }
        .onChange(of: focusEntryToken) { _, _ in
            // Keep the last used pill, and start on Play.
            focusedButton = buttons.contains(lastButton) ? lastButton : .play
        }
        .onChange(of: isActive) { _, active in
            if active {
                resumeFromRecede()
            } else {
                pauseWhileReceded()
            }
        }
        .task(id: AutoAdvanceKey(
            index: index,
            count: items.count,
            isActive: isActive,
            epoch: runEpoch
        )) {
            guard isActive, items.count > 1, pausedAt == nil else { return }
            let duration = Self.slideDuration
            let elapsed = Date().timeIntervalSince(dwellStart)
            let remaining = max(0, duration - elapsed)
            // The gauge picks up where it is and fills over the remaining time.
            setProgress(min(max(elapsed / duration, 0), 1), animated: false)
            if remaining > 0 {
                withAnimation(.linear(duration: remaining)) { progress = 1 }
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
            }
            advance()
        }
    }

    private struct AutoAdvanceKey: Equatable {
        let index: Int
        let count: Int
        let isActive: Bool
        let epoch: Int
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        ZStack {
            if let previousBackdropImage {
                Image(uiImage: previousBackdropImage)
                    .resizable()
                    .scaledToFill()
            }
            if let backdropImage {
                Image(uiImage: backdropImage)
                    .resizable()
                    .scaledToFill()
                    .opacity(backdropFade)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .allowsHitTesting(false)
        .task(id: backdropURL) {
            guard let url = backdropURL else { return }
            guard let request = ArtworkImage.request(for: url) else { return }
            guard let image = try? await ImagePipeline.shared.image(for: request), !Task.isCancelled else { return }
            // Keep the old picture until the new one is ready, then crossfade.
            let hadPicture = backdropImage != nil
            previousBackdropImage = backdropImage
            backdropImage = image
            if hadPicture {
                backdropFade = 0
                withAnimation(.easeInOut(duration: 0.6)) { backdropFade = 1 }
                try? await Task.sleep(for: .seconds(0.65))
                guard !Task.isCancelled else { return }
            }
            previousBackdropImage = nil
        }
    }

    private var scrim: some View {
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
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - Details

    /// The logo always fills the same fixed box, so the lines below it never
    /// move when the slide changes.
    @ViewBuilder
    private var titleBlock: some View {
        Group {
            if let logoURL {
                LazyImage(request: ArtworkImage.request(for: logoURL)) { state in
                    if let image = state.image {
                        image.resizable().scaledToFit()
                    } else {
                        titleText
                    }
                }
            } else {
                titleText
            }
        }
        .frame(
            width: PelagicaTheme.heroLogoWidth,
            height: PelagicaTheme.heroLogoHeight,
            alignment: .bottomLeading
        )
        .padding(.bottom, PelagicaTheme.heroTitleBottomPadding)
    }

    private var titleText: some View {
        Text(currentItem?.seriesName ?? currentItem?.name ?? "")
            .font(.system(size: PelagicaTheme.heroTitleSize, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: PelagicaTheme.heroTitleWidth, alignment: .leading)
    }

        /// The metadata line, with the year first: one 23 pt medium
    /// line, parts joined with dots, at the hero copy width. A blank line keeps
    /// its height when a slide has no metadata.
    private var metadataRow: some View {
        let metadata = HeroCopy.metadataText(for: currentItem)
        return Text(metadata ?? " ")
            .font(.system(size: PelagicaTheme.heroMetadataSize, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .opacity(metadata == nil ? 0 : 1)
            .frame(maxWidth: PelagicaTheme.heroDescriptionWidth, alignment: .leading)
    }

        private var overviewText: some View {
        Text(currentItem?.overview ?? "")
            .font(.system(size: PelagicaTheme.heroDescriptionSize))
            .lineSpacing(PelagicaTheme.heroDescriptionLineSpacing)
            .foregroundStyle(.white)
            .lineLimit(PelagicaTheme.heroDescriptionLines, reservesSpace: true)
            .frame(maxWidth: PelagicaTheme.heroDescriptionWidth, alignment: .topLeading)
    }

    // MARK: - Actions

    private var buttonRow: some View {
        // Invisible 1x1 focus targets on both edges. A native focus move onto
        // a guard starts the paging, so a move between pills never pages.
        HStack(spacing: 0) {
            focusGuard(.leftGuard)
            HStack(spacing: PelagicaTheme.heroPillSpacing) {
                ForEach(buttons, id: \.self) { button in
                    buttonView(button)
                }
            }
            focusGuard(.rightGuard)
        }
        .focusScope(namespace)
        .focusSection()
        .onMoveCommand(perform: handleMove)
    }

    private func focusGuard(_ button: HeroButton) -> some View {
        Color.clear
            .frame(width: 1, height: 1)
            .focusable(items.count > 1)
            .focused($focusedButton, equals: button)
            .focusEffectDisabled()
            .accessibilityHidden(true)
    }

    /// Hero buttons: one labelled Play/Resume pill and round icon pills
    /// for Watchlist, More Info and Next. The icon pills carry no text.
    @ViewBuilder
    private func buttonView(_ button: HeroButton) -> some View {
        switch button {
        case .play:
            heroPill(.play, action: play) {
                HStack(spacing: 16) {
                    Image(systemName: "play.fill")
                    if let progress = resumeProgress {
                        ResumeBar(progress: progress, onLight: focusedButton == .play)
                        if let trailing = resumeTrailing {
                            Text(trailing)
                        }
                    } else {
                        Text(playTitle)
                    }
                }
            }
            .prefersDefaultFocus(true, in: namespace)

        case .watchlist:
            heroPill(.watchlist, isIconOnly: true, action: model.toggleFavorite) {
                Image(systemName: model.isFavorite ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel(Text(model.isFavorite ? "Remove from Watchlist" : "Add to Watchlist"))
            .disabled(model.isTogglingFavorite)

        case .moreInfo:
            heroPill(.moreInfo, isIconOnly: true, action: openDetail) {
                Image(systemName: "info.circle")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel(Text(Strings.Home.moreInfo))

        case .next:
            heroPill(.next, isIconOnly: true, action: advance) {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel(Text(Strings.Home.nextSlide))

        case .leftGuard, .rightGuard:
            EmptyView()
        }
    }

    /// The in-progress fraction, only when the title is really part-watched.
    private var resumeProgress: Double? {
        guard let ticks = currentItem?.runTimeTicks, ticks > 0 else { return nil }
        let position = Double(currentItem?.userData?.playbackPositionTicks ?? 0)
        guard position > 0 else { return nil }
        let fraction = position / Double(ticks)
        guard fraction > 0, fraction < 1 else { return nil }
        return fraction
    }

    private var playTitle: String {
        if resumeProgress != nil { return Strings.Common.resume }
        if let seasonEpisodeText { return "\(Strings.Home.playNow) \(seasonEpisodeText)" }
        return Strings.Home.playNow
    }

    /// Resume trailing: "S5 E12 • 43m", or just the time left.
    private var resumeTrailing: String? {
        let parts = [seasonEpisodeText, remainingText].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }

    private var seasonEpisodeText: String? {
        guard
            let item = currentItem,
            item.type == .episode,
            let season = item.parentIndexNumber,
            let episode = item.indexNumber
        else { return nil }
        return "S\(season) E\(episode)"
    }

    private var remainingText: String? {
        guard let ticks = currentItem?.runTimeTicks, ticks > 0 else { return nil }
        let position = currentItem?.userData?.playbackPositionTicks ?? 0
        let minutes = Int((Double(ticks - position) / 600_000_000).rounded())
        guard minutes > 0 else { return nil }
        let hours = minutes / 60
        let rest = minutes % 60
        return hours > 0 ? "\(hours)h \(rest)m" : "\(rest)m"
    }

    /// One hero pill: a smoked capsule when idle, a white capsule with dark
    /// ink when focused, a 1.06 lift and a soft shadow. The system focus
    /// effect is off so the pill keeps its size.
    private func heroPill<Content: View>(
        _ button: HeroButton,
        isIconOnly: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Content
    ) -> some View {
        let selected = focusedButton == button

        // A Button paints tvOS's white focus platter, which spreads past the
        // pill. A focusable view with a tap gesture has no platter.
        return label()
                .font(.body)
                .foregroundStyle(selected ? Color.black : Color.white)
                .lineLimit(1)
                .padding(.horizontal, isIconOnly ? 0 : PelagicaTheme.heroPillHorizontalPadding)
                .frame(minWidth: PelagicaTheme.heroPillHeight)
                .frame(height: PelagicaTheme.heroPillHeight)
                .background {
                    ZStack {
                        // Idle pill: smoked capsule with a hairline edge.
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
                .focused($focusedButton, equals: button)
                .focusEffectDisabled()
                .onTapGesture {
                    noteInteraction()
                    action()
                }
                .accessibilityAddTraits(.isButton)
    }

    private func handleMove(_ direction: MoveCommandDirection) {
        guard focusedButton != nil else { return }
        noteInteraction()
        if direction == .down {
            onEnterShowcase()
        }
    }

    // MARK: - Auto-advance

    /// Any remote input pauses auto-advance, and it resumes after a short idle.
    private func noteInteraction() {
        guard isActive, items.count > 1 else { return }
        if pausedAt == nil {
            freezeProgress()
            pausedAt = Date()
            runEpoch += 1
        }
        resumeWork?.cancel()
        resumeWork = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.resumeAfterIdle))
            guard !Task.isCancelled else { return }
            resumeAfterInteraction()
        }
    }

    /// Paused while the rows own the screen. No idle timer is armed.
    private func pauseWhileReceded() {
        resumeWork?.cancel()
        resumeWork = nil
        guard items.count > 1 else { return }
        if pausedAt == nil {
            freezeProgress()
            pausedAt = Date()
            runEpoch += 1
        }
    }

    /// Back from the rows: start a fresh full dwell.
    private func resumeFromRecede() {
        guard isActive, pausedAt != nil else { return }
        restartDwell()
        runEpoch += 1
    }

    /// Back from an input pause: carry on from the frozen point.
    private func resumeAfterInteraction() {
        guard isActive, let pausedAt else { return }
        dwellStart = dwellStart.addingTimeInterval(Date().timeIntervalSince(pausedAt))
        self.pausedAt = nil
        resumeWork = nil
        runEpoch += 1
    }

    private func restartDwell() {
        dwellStart = .now
        pausedAt = nil
        resumeWork?.cancel()
        resumeWork = nil
    }

    /// Stops the gauge at the elapsed fraction without a jump.
    private func freezeProgress() {
        let elapsed = Date().timeIntervalSince(dwellStart)
        setProgress(min(max(CGFloat(elapsed / Self.slideDuration), 0), 1), animated: false)
    }

    private var pagingDots: some View {
        HStack(spacing: PelagicaTheme.dotSpacing) {
            ForEach(items.indices, id: \.self) { position in
                if position == index {
                    Capsule()
                        .fill(.white.opacity(0.35))
                        .frame(width: PelagicaTheme.activeDotWidth, height: PelagicaTheme.dotSize)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(
                                    width: PelagicaTheme.activeDotWidth * progress,
                                    height: PelagicaTheme.dotSize
                                )
                        }
                } else {
                    Circle()
                        .fill(.white.opacity(0.35))
                        .frame(width: PelagicaTheme.dotSize, height: PelagicaTheme.dotSize)
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: index)
        .frame(height: PelagicaTheme.dotSize)
    }

    // MARK: - Actions

    private func play() {
        guard let item = currentItem else { return }
        if item.type == .series, let next = model.nextEpisode {
            navigation.playbackTarget = PlaybackTarget(
                item: next,
                startTicks: next.userData?.playbackPositionTicks ?? 0
            )
        } else if item.type == .movie || item.type == .episode {
            navigation.playbackTarget = PlaybackTarget(
                item: item,
                startTicks: item.userData?.playbackPositionTicks ?? 0
            )
        } else {
            openDetail()
        }
    }

    private func openDetail() {
        guard let item = currentItem else { return }
        navigation.openItem(item)
    }

    private func advance() {
        guard items.count > 1 else { return }
        restartDwell()
        setProgress(0, animated: false)
        index = (index + 1) % items.count
    }

    private func goBack() {
        guard items.count > 1 else { return }
        restartDwell()
        setProgress(0, animated: false)
        index = (index - 1 + items.count) % items.count
    }

    private func setProgress(_ value: CGFloat, animated: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = !animated
        withTransaction(transaction) { progress = value }
    }

    // MARK: - Images

    private var backdropURL: URL? {
        guard
            let item = currentItem,
            let id = item.id,
            let client = appState.client,
            let tag = item.backdropImageTags?.first
        else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.backdrop.rawValue,
            parameters: .init(fillWidth: 1920, fillHeight: 1080, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }

    private var logoURL: URL? {
        guard
            let item = currentItem,
            let id = item.id,
            let client = appState.client,
            let tag = item.imageTags?["Logo"]
        else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.logo.rawValue,
            parameters: .init(fillWidth: 800, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
}

/// Resume bar: a 75 by 10 pt capsule between the play glyph and the time
/// left. Dark ink on the white focused pill, light ink when idle.
private struct ResumeBar: View {
    let progress: Double
    let onLight: Bool

    private let width: CGFloat = 75
    private let height: CGFloat = 10

    var body: some View {
        Capsule()
            .fill(onLight ? Color.black.opacity(0.22) : Color.white.opacity(0.3))
            .frame(width: width, height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(onLight ? Color.black.opacity(0.85) : Color.white)
                        .frame(
                            width: min(proxy.size.width, max(height, proxy.size.width * progress)),
                            height: height
                        )
                }
            }
            .animation(.easeInOut(duration: 0.2), value: onLight)
    }
}

/// Shared hero copy: the metadata line and the ratings row, used by the carousel
/// and the showcase so both show the same facts for a title.
enum HeroCopy {
    /// The year, then the genres, joined with dots.
    static func metadataText(for item: BaseItemDto?) -> String? {
        var parts: [String] = []
        if let year = item?.productionYear {
            parts.append(String(year))
        }
        parts.append(contentsOf: displayGenres(item?.genres ?? []))
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    /// Genre names: trim, fold the Sci-Fi names
    /// into one label, drop duplicates, then let "Sci-Fi & Fantasy" replace the
    /// separate Sci-Fi and Fantasy entries.
    static func displayGenres(_ genres: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = genres.compactMap { genre in
            let trimmed = genre.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased().unicodeScalars
                .filter(CharacterSet.alphanumerics.contains)
                .map(String.init)
                .joined()
            let name: String
            switch key {
            case "sciencefiction", "scifi", "scifiction":
                name = "Sci-Fi"
            case "sciencefictionfantasy", "sciencefictionandfantasy",
                 "scififantasy", "scifiandfantasy",
                 "scifictionfantasy", "scifictionandfantasy":
                name = "Sci-Fi & Fantasy"
            default:
                name = trimmed
            }
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { return nil }
            return name
        }
        let compoundKey = "sci-fi & fantasy"
        if result.contains(where: { $0.lowercased() == compoundKey }) {
            result.removeAll {
                let key = $0.lowercased()
                return key == "sci-fi" || key == "fantasy"
            }
        }
        return result
    }
}

/// Ratings row: a gold star for the community score, then the critics.
struct HeroRatingsRow: View {
    let item: BaseItemDto?

    var body: some View {
        HStack(spacing: 14) {
            if let rating = item?.communityRating {
                symbolBadge("star.fill", color: Color(red: 0.96, green: 0.76, blue: 0.20), text: String(format: "%.1f", rating), size: 19)
            }

            if let rating = item?.criticRating {
                // Rotten Tomatoes mark: fresh from 60% up, rotten below.
                let fresh = rating >= 60
                imageBadge(
                    fresh ? "RatingTomatoFresh" : "RatingTomatoRotten",
                    aspect: fresh ? 0.967 : 1.029,
                    text: "\(Int(rating.rounded()))%"
                )
            }
        }
    }

    private func symbolBadge(_ symbol: String, color: Color, text: String, size: CGFloat = 24) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
            ratingText(text)
        }
        .fixedSize()
    }

    /// A branded rating mark, sized to match the score text.
    private func imageBadge(_ name: String, aspect: CGFloat, text: String) -> some View {
        let mass: CGFloat = 24 * 0.95
        return HStack(spacing: 4) {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: mass * sqrt(aspect), height: mass / sqrt(aspect))
            ratingText(text)
        }
        .fixedSize()
    }

    private func ratingText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: PelagicaTheme.heroMetadataSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white)
    }
}
