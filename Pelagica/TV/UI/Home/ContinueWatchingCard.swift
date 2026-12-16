//
//  ContinueWatchingCard.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

/// A landscape card: the wide picture at the small display size, a
/// progress bar, and the system tvOS focus effect.
struct ContinueWatchingCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let item: BaseItemDto
    var titleText: String = ""
    var detailText: String = ""
    /// The Showcase rows hide labels.
    var showsCaption: Bool = true
    var onFocus: (() -> Void)? = nil
    /// Bumped by the row when this card should take focus.
    var focusRequest: Int = 0

    private let width = PelagicaTheme.continueWatchingWidth

    var body: some View {
        VStack(alignment: .leading, spacing: PelagicaTheme.cardCaptionSpacing) {
            FocusableCard(onFocusChange: { focused in
                if focused { onFocus?() }
            }, focusRequest: focusRequest, action: { navigation.openItem(item) }) { _ in
                artwork
            }
            .frame(width: width, height: width / PelagicaTheme.landscapeAspectRatio)

            if showsCaption {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: PelagicaTheme.cardTitleSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if !detailText.isEmpty {
                        Text(detailText)
                            .font(.system(size: PelagicaTheme.cardSubtitleSize))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(width: width, alignment: .leading)
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private var artwork: some View {
        ZStack(alignment: .bottom) {
            Color.white.opacity(0.06)

            LazyImage(request: ArtworkImage.request(for: imageURL)) { state in
                if let image = state.image {
                    image
                        .resizable()
                        .scaledToFill()
                } else {
                    SkeletonView()
                }
            }

            if let progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Color.black.opacity(0.4)
                        Color.white.frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.landscapeCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
    }

    private var progress: CGFloat? {
        guard
            let runtime = item.runTimeTicks, runtime > 0,
            let position = item.userData?.playbackPositionTicks
        else { return nil }
        return min(max(CGFloat(position) / CGFloat(runtime), 0), 1)
    }

    private var imageURL: URL? {
        guard let client = appState.client else { return nil }
        let pixelWidth = Int((width * displayScale).rounded())
        let pixelHeight = Int((width * displayScale / PelagicaTheme.landscapeAspectRatio).rounded())
        let source = ItemImages.backdropLandscape(item)
        return ItemImages.url(source, client: client, width: pixelWidth, height: pixelHeight)
    }
}
