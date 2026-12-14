//
//  HomeMediaBar.swift
//  Pelagica
//

import Get
import JellyfinAPI
import SwiftUI

struct HomeMediaBar: View {
    @EnvironmentObject private var appState: AppState

    let items: [BaseItemDto]
    let showFavoriteButton: Bool
    var onButtonFocused: () -> Void = {}

    /// How long each item stays on screen before going to the next one. Zoom and the dot
    /// progress are over that duration.
    private static let slideDuration: Double = 8
    private static let backdropZoom: CGFloat = 1.08

    @Environment(\.scenePhase) private var scenePhase
    @State private var index = 0
    /// 0 to 1 over `slideDuration`. Fills the active dot.
    @State private var progress: CGFloat = 1
    @StateObject private var model = MediaBarModel()
    @State private var isScrolledIntoView = true
    @State private var isOnScreen = false

    private enum FocusableButton: Hashable {
        case play, favorite
    }

    @Namespace private var namespace
    @FocusState private var focusedButton: FocusableButton?

    private var currentItem: BaseItemDto? {
        items.indices.contains(index) ? items[index] : nil
    }

    private var shouldAutoAdvance: Bool {
        items.count > 1 && isOnScreen && isScrolledIntoView && scenePhase == .active
    }

    private struct AutoAdvanceKey: Equatable {
        let itemID: String?
        let isActive: Bool
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            backdrop
                .id(currentItem?.id)
                .ignoresSafeArea(edges: [.top, .horizontal])
            
            scrim
                .ignoresSafeArea(edges: [.top, .horizontal])
            
            VStack(alignment: .leading, spacing: 24) {
                // Only the text follows the item id. The buttons keep their identity, so focus
                // stays on the same button when the bar moves to another item.
                VStack(alignment: .leading, spacing: 24) {
                    titleBlock
                    metadataRow
                    genresText
                    overviewText
                }
                .id(currentItem?.id)

                buttonsRow
                paginationDots
            }
            .frame(maxWidth: 900, alignment: .leading)
            .padding(.horizontal, 90)
            .padding(.bottom, 90)
        }
        .frame(height: 1100)
        .clipped()
        .task(id: currentItem?.id) {
            model.bind(appState: appState)
            await model.show(currentItem)
        }
        .task(id: AutoAdvanceKey(itemID: currentItem?.id, isActive: shouldAutoAdvance)) {
            guard shouldAutoAdvance else {
                setProgress(1, animated: false)
                return
            }
            setProgress(0, animated: false)
            withAnimation(.linear(duration: Self.slideDuration)) { progress = 1 }
            try? await Task.sleep(for: .seconds(Self.slideDuration))
            guard !Task.isCancelled else { return }
            showNext()
        }
        .onScrollVisibilityChange(threshold: 0.5) { isScrolledIntoView = $0 }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .onChange(of: focusedButton) { _, newValue in
            if newValue != nil { onButtonFocused() }
        }
        // A swipe on the remote's touch surface arrives here as a left or right move
        // command, because no button to the side of the focused one takes it.
        .onMoveCommand { direction in
            switch direction {
            case .left: showPrevious()
            case .right: showNext()
            default: break
            }
        }
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        CachedAsyncImage(url: backdropURL) { phase in
            if let image = phase.image {
                SlowZoomImage(image: image, zoom: Self.backdropZoom, duration: Self.slideDuration)
            } else {
                // Never draw nothing here. An empty view is pruned from the hierarchy, and its
                // load task is never run, so the picture could never arrive.
                Color.clear
            }
        }
    }

    private var scrim: some View {
        ZStack {
            LinearGradient(
                colors: [.black, .black.opacity(0.6), .clear],
                startPoint: .bottom,
                endPoint: .top
            )
            LinearGradient(
                colors: [.black.opacity(0.85), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    // MARK: - Text

    private var titleText: some View {
        Text(currentItem?.name ?? "")
            .font(.system(size: 56, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(height: 140, alignment: .bottomLeading)
    }
    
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
            .frame(maxWidth: 560, maxHeight: 150, alignment: .leading)
        } else {
            titleText
        }
    }

    private var metadataRow: some View {
        HStack(spacing: 20) {
            if let year = currentItem?.productionYear {
                Text(year, format: .number.grouping(.never))
            }

            if let rating = currentItem?.communityRating {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill")
                    Text(String(format: "%.1f", rating))
                }
            }

            if let durationText {
                Text(durationText)
            }

            if let officialRating = currentItem?.officialRating {
                Text(officialRating)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.white.opacity(0.4), lineWidth: 1.5)
                    )
            }
        }
        .font(.system(size: 22, weight: .medium))
        .foregroundStyle(.white)
    }

    private var durationText: String? {
        if currentItem?.type == .series {
            let seasonCount = currentItem?.childCount ?? 1
            return Strings.Common.seasonCount(seasonCount)
        }

        guard let ticks = currentItem?.runTimeTicks else { return nil }
        let totalMinutes = Int(Double(ticks) / 600_000_000)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    private var genresText: some View {
        Text(currentItem?.genres?.joined(separator: " ⋅ ") ?? "")
            .font(.system(size: 22))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
            .frame(height: 34, alignment: .leading)
    }

    private var overviewText: some View {
        Text(currentItem?.overview ?? "")
            .font(.system(size: 22))
            .foregroundStyle(.white)
            .lineLimit(3)
            .multilineTextAlignment(.leading)
            .frame(height: 96, alignment: .topLeading)
    }

    // MARK: - Actions

    private var buttonsRow: some View {
        HStack(spacing: 20) {
            NavigationLink(value: currentItem.map { ItemDetailRoute(item: $0) }) {
                Label(Strings.Home.play, systemImage: "play.fill")
            }
            .buttonStyle(DetailActionButtonStyle(emphasis: .primary))
            .prefersDefaultFocus(true, in: namespace)
            .focused($focusedButton, equals: .play)

            if showFavoriteButton {
                Button(action: model.toggleFavorite) {
                    Label(model.isFavorite ? Strings.Item.unfavorite : Strings.Item.favorite, systemImage: model.isFavorite ? "heart.fill" : "heart")
                }
                .buttonStyle(DetailActionButtonStyle(emphasis: .secondary))
                .disabled(model.isTogglingFavorite)
                .focused($focusedButton, equals: .favorite)
            }

        }
        .focusScope(namespace)
    }

    private var paginationDots: some View {
        HStack(spacing: 10) {
            ForEach(items.indices, id: \.self) { position in
                if position == index {
                    Capsule()
                        .fill(.white.opacity(0.35))
                        .frame(width: 24, height: 8)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(width: 24 * progress, height: 8)
                        }
                } else {
                    Capsule()
                        .fill(.white.opacity(0.35))
                        .frame(width: 8, height: 8)
                }
            }
        }
        .frame(height: 8)
        .animation(.easeInOut(duration: 0.3), value: index)
    }

    /// The dot progress must not animate when the bar jumps to another item.
    private func setProgress(_ value: CGFloat, animated: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = !animated
        withTransaction(transaction) { progress = value }
    }

    private func showNext() {
        guard items.count > 1 else { return }
        setProgress(0, animated: false)
        withAnimation(.easeInOut(duration: 0.4)) {
            index = (index + 1) % items.count
        }
    }

    private func showPrevious() {
        guard items.count > 1 else { return }
        setProgress(0, animated: false)
        withAnimation(.easeInOut(duration: 0.4)) {
            index = (index - 1 + items.count) % items.count
        }
    }

    // MARK: - Images

    private var backdropURL: URL? {
        guard let currentItem, let id = currentItem.id, let client = appState.client, let tag = currentItem.backdropImageTags?.first else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.backdrop.rawValue,
            parameters: .init(fillWidth: 1920, fillHeight: 1080, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
    
    private var logoURL: URL? {
        guard let currentItem, let id = currentItem.id, let client = appState.client, let tag = currentItem.imageTags?["Logo"] else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.logo.rawValue,
            parameters: .init(fillWidth: 800, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }
}

private struct SlowZoomImage: View {
    let image: Image
    let zoom: CGFloat
    let duration: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isZoomed = false

    var body: some View {
        image
            .resizable()
            .scaledToFill()
            .scaleEffect(isZoomed && !reduceMotion ? zoom : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: duration)) {
                    isZoomed = true
                }
            }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        HomeMediaBar(
            items: [BaseItemDto(name: "Preview Item", overview: "A short preview overview.")],
            showFavoriteButton: true
        )
    }
    .environmentObject(AppState())
}
