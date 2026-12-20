//
//  HomeRowCards.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

private let homeCardFocusRing = Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255)

private struct HomeCardFocusModifier: ViewModifier {
    let sharedFocus: FocusState<HomeCardFocus?>.Binding?
    let sharedFocusID: HomeCardFocus?
    let localFocus: FocusState<Bool>.Binding

    @ViewBuilder
    func body(content: Content) -> some View {
        if let sharedFocus, let sharedFocusID {
            content.focused(sharedFocus, equals: sharedFocusID)
        } else {
            content.focused(localFocus)
        }
    }
}

// MARK: - Cards

struct PosterCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var localFocus: Bool

    private var isFocused: Bool {
        if let homeFocus, let homeFocusID {
            return homeFocus.wrappedValue == homeFocusID
        }
        return localFocus
    }

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        Button {
            onSelect(item)
        } label: {
            VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
                artwork
                labels
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onChange(of: isFocused) { _, focused in
            if focused { onFocus(item) }
        }
    }

    /// Card labels: title, episode or time left, then episode number with the
    /// time left.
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

struct HomeLandscapeCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

    @FocusState private var localFocus: Bool

    private var isFocused: Bool {
        if let homeFocus, let homeFocusID {
            return homeFocus.wrappedValue == homeFocusID
        }
        return localFocus
    }

    private var width: CGFloat { PelagicaTheme.continueWatchingWidth }
    private var height: CGFloat { width / PelagicaTheme.landscapeAspectRatio }

    var body: some View {
        Button {
            onSelect(item)
        } label: {
            VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
                artwork
                labels
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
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

    /// Card labels: title, episode or time left, then episode number with the
    /// time left.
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
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

    @FocusState private var localFocus: Bool

    private var isFocused: Bool {
        if let homeFocus, let homeFocusID {
            return homeFocus.wrappedValue == homeFocusID
        }
        return localFocus
    }

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        Button(action: action) {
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
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .accessibilityLabel(Text("See All"))
    }
}
