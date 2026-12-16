//
//  ItemCard.swift
//  Pelagica
//

import JellyfinAPI
import NukeUI
import SwiftUI

/// A poster card: the artwork alone, at the small display size, with
/// the system tvOS focus effect. Mixed labels hide the name when the poster
/// carries its own title logo.
struct ItemCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    let item: BaseItemDto
    var detailText: (BaseItemDto) -> String = { item in
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }
    /// Nil follows the Mixed label rule. Set to override.
    var showsCaption: Bool? = nil
    /// Called when the card gains focus, so a pinned row can slide into place.
    var onFocus: (() -> Void)? = nil
    /// Bumped by the row when this card should take focus.
    var focusRequest: Int = 0

    private var showsLabel: Bool {
        showsCaption ?? !CardLabels.areHidden(inShowcase: false, item: item)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PelagicaTheme.cardCaptionSpacing) {
            FocusableCard(onFocusChange: { focused in
                if focused { onFocus?() }
            }, focusRequest: focusRequest, action: { navigation.openItem(item) }) { _ in
                artwork
            }
            .frame(
                width: PelagicaTheme.posterWidth,
                height: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
            )

            if showsLabel {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name ?? Strings.Common.noTitle)
                        .font(.system(size: PelagicaTheme.cardTitleSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(detailText(item))
                        .font(.system(size: PelagicaTheme.cardSubtitleSize))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(width: PelagicaTheme.posterWidth, alignment: .leading)
            }
        }
        .frame(width: PelagicaTheme.posterWidth, alignment: .leading)
    }

    private var artwork: some View {
        ZStack {
            Color.white.opacity(0.06)

            LazyImage(request: ArtworkImage.request(for: imageURL)) { state in
                if let image = state.image {
                    image
                        .resizable()
                        .scaledToFill()
                } else if state.error != nil {
                    Image(systemName: "film")
                        .font(.system(size: 32))
                        .foregroundStyle(.white.opacity(0.3))
                } else {
                    SkeletonView()
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if item.userData?.isPlayed == true {
                WatchedBadge()
                    .padding(PelagicaTheme.watchedBadgeInset)
            }
        }
    }

    private var imageURL: URL? {
        guard let client = appState.client else { return nil }
        let pixelWidth = Int((PelagicaTheme.posterWidth * displayScale).rounded())
        let pixelHeight = Int((PelagicaTheme.posterWidth * displayScale / PelagicaTheme.posterAspectRatio).rounded())
        return ArtworkURL.card(
            for: item,
            client: client,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight
        )
    }
}
