//
//  ItemDetailCastSection.swift
//  Pelagica
//
//  Cast, extras and related rails from Strimr's tvOS detail page.
//

import JellyfinAPI
import NukeUI
import SwiftUI

// MARK: - Cast

struct DetailCastMember: Identifiable {
    let id: String
    let personID: String?
    let name: String
    let character: String?
    let imageURL: URL?
}

struct DetailCastSection: View {
    let cast: [DetailCastMember]
    let isLoading: Bool
    let onSelectPerson: (DetailCastMember) -> Void

    var body: some View {
        if isLoading || !cast.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Divider()

                MediaHubSection(title: DetailStrings.castTitle) {
                    if cast.isEmpty {
                        CastSkeleton()
                    } else {
                        CastCarousel(cast: cast, onSelectPerson: onSelectPerson)
                    }
                }
            }
            .padding(.horizontal, LayoutMetrics.detailSectionMargin)
            .padding(.bottom, 32)
        }
    }
}

struct CastCarousel: View {
    let cast: [DetailCastMember]
    let onSelectPerson: (DetailCastMember) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(cast) { member in
                    DetailCastCard(
                        member: member,
                        onSelect: member.personID != nil ? { onSelectPerson(member) } : nil
                    )
                }
            }
            .padding(.vertical, LayoutMetrics.railVerticalInset)
        }
        .scrollClipDisabled()
        .focusSection()
    }
}

struct DetailCastCard: View {
    let member: DetailCastMember
    let onSelect: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private let avatarSize = LayoutMetrics.castAvatarSize

    var body: some View {
        if let onSelect {
            content
                .contentShape(Rectangle())
                .focusable()
                .focused($isFocused)
                .onTapGesture(perform: onSelect)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: LayoutMetrics.cardLabelSpacing) {
            avatar
                .cardFocusStyle(isFocused: isFocused)

            labels
        }
        .frame(width: LayoutMetrics.castCardWidth)
        .accessibilityElement(children: .combine)
    }

    private var avatar: some View {
        Circle()
            .fill(.surfaceSubtle)
            .overlay {
                if let request = ArtworkImage.request(for: member.imageURL) {
                    LazyImage(request: request) { state in
                        if let image = state.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: avatarSize, height: avatarSize)
            .clipShape(Circle())
    }

    private var placeholder: some View {
        Image(systemName: "person.fill")
            .font(.system(size: avatarSize * 0.4))
            .foregroundStyle(.textTertiary)
    }

    private var labels: some View {
        VStack(spacing: 2) {
            Text(member.name)
                .font(.cardTitle)
                .foregroundStyle(.textPrimary.opacity(isFocused ? 1 : 0.45))
                .lineLimit(2)
            if let character = member.character {
                Text(character)
                    .font(.cardMetadata)
                    .foregroundStyle(.textSecondary)
                    .opacity(isFocused ? 1 : 0.32 / 0.65)
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        // Follows the bottom edge of the focused avatar so the lifted photo does not cover its caption.
        .offset(y: isFocused && !reduceMotion ? avatarSize * (CardFocusStyle.focusedScale - 1) / 2 : 0)
        .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: isFocused)
    }
}

struct CastSkeleton: View {
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(0 ..< 8, id: \.self) { _ in
                    VStack(spacing: LayoutMetrics.cardLabelSpacing) {
                        Circle()
                            .fill(.surfaceSubtle)
                            .frame(width: LayoutMetrics.castAvatarSize, height: LayoutMetrics.castAvatarSize)
                        VStack(spacing: 2) {
                            SkeletonLine(font: .cardTitle, fraction: 1)
                                .frame(width: LayoutMetrics.castCardWidth * 0.7)
                            SkeletonLine(font: .cardMetadata, fraction: 1)
                                .frame(width: LayoutMetrics.castCardWidth * 0.5)
                        }
                    }
                    .frame(width: LayoutMetrics.castCardWidth)
                }
            }
            .padding(.vertical, LayoutMetrics.railVerticalInset)
        }
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(DetailStrings.loading))
    }
}

// MARK: - Extras

struct DetailExtrasSection: View {
    let extras: [BaseItemDto]
    let client: JellyfinClient?
    let onPlay: (BaseItemDto) -> Void

    var body: some View {
        if !extras.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Divider()

                MediaHubSection(title: DetailStrings.extrasTitle) {
                    DetailMediaCarousel(
                        layout: .landscape,
                        items: extras,
                        client: client,
                        onSelect: onPlay
                    )
                }
            }
            .padding(.horizontal, LayoutMetrics.detailSectionMargin)
        }
    }
}

// MARK: - Related hubs

struct DetailRelatedHubsSection: View {
    let items: [BaseItemDto]
    let isLoading: Bool
    let errorMessage: String?
    let client: JellyfinClient?
    let onSelectItem: (BaseItemDto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()

            relatedContent
        }
        .padding(.horizontal, LayoutMetrics.detailSectionMargin)
        .padding(.bottom, 32)
    }

    @ViewBuilder
    private var relatedContent: some View {
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.facts)
        } else if isLoading, items.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(DetailStrings.loadingRelated)
                    .font(.facts)
                    .foregroundStyle(.secondary)
            }
        } else if items.isEmpty {
            Text(DetailStrings.noRelated)
                .font(.facts)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 20) {
                MediaHubSection(title: DetailStrings.similarTitle) {
                    DetailMediaCarousel(
                        layout: .portrait,
                        items: items,
                        client: client,
                        onSelect: onSelectItem
                    )
                }
            }
        }
    }
}

// MARK: - Hub section and carousel

struct MediaHubSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.sectionTitle)
                .foregroundStyle(.textPrimary)

            content
        }
    }
}

struct DetailMediaCarousel: View {
    let layout: MediaCarouselLayout
    let items: [BaseItemDto]
    let client: JellyfinClient?
    let onSelect: (BaseItemDto) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: layout)) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    DetailMediaCard(
                        layout: layout,
                        item: item,
                        client: client,
                        onTap: { onSelect(item) }
                    )
                }
            }
            .padding(.vertical, LayoutMetrics.railVerticalInset)
        }
        .scrollClipDisabled()
        .focusSection()
    }
}

struct DetailMediaCard: View {
    let layout: MediaCarouselLayout
    let item: BaseItemDto
    let client: JellyfinClient?
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    var body: some View {
        let size = LayoutMetrics.cardSize(for: layout)
        VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
            artwork(size: size)
                .cardFocusStyle(isFocused: isFocused)

            labels
        }
        .frame(width: size.width, alignment: .leading)
        .focusable()
        .focused($isFocused)
        .onPlayPauseCommand(perform: onTap)
        .onTapGesture(perform: onTap)
    }

    private func artwork(size: CGSize) -> some View {
        let url: URL? = switch layout {
        case .portrait:
            DetailArtwork.portraitURL(for: item, client: client)
        case .landscape:
            DetailArtwork.landscapeURL(for: item, client: client)
        }
        return Group {
            if let request = ArtworkImage.request(for: url) {
                LazyImage(request: request) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            } else {
                Color.clear
            }
        }
        .frame(width: size.width, height: size.height)
        .background(.surfaceSubtle)
        .mediaArtworkStyle()
        .overlay(alignment: .topTrailing) {
            DetailWatchStatusBadge(item: item)
        }
        .overlay(alignment: .bottomLeading) {
            if let progress = item.detailProgress {
                CardProgressBar(progress: progress)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
            }
        }
    }

    private var labels: some View {
        let remainingTime = item.detailRemainingTimeText
        let remainingLine: CaptionLine? = remainingTime == nil ? nil : (item.type == .episode ? .tertiary : .secondary)
        let secondary = cardSecondaryLabel(remainingTime: remainingLine == .secondary ? remainingTime : nil)
        let tertiary = cardTertiaryLabel(remainingTime: remainingLine == .tertiary ? remainingTime : nil)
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
        .offset(y: isFocused && !reduceMotion ? LayoutMetrics.cardSize(for: layout).height * (CardFocusStyle.focusedScale - 1) / 2 : 0)
        .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: isFocused)
    }

    private enum CaptionLine {
        case secondary
        case tertiary
    }

    private var metadataOpacity: Double {
        isFocused ? 1 : 0.32 / 0.65
    }

    private func cardSecondaryLabel(remainingTime: String?) -> String? {
        switch item.type {
        case .episode:
            return item.name
        case .season:
            return item.name ?? joined(remainingTime, item.productionYear.map(String.init))
        case .series:
            return joined(remainingTime, item.productionYear.map(String.init))
        case .movie:
            return joined(remainingTime, item.productionYear.map(String.init))
        default:
            if item.detailIsClip { return remainingTime }
            return joined(remainingTime, item.productionYear.map(String.init))
        }
    }

    private func cardTertiaryLabel(remainingTime: String?) -> String? {
        guard item.type == .episode else { return nil }
        return joined(item.detailEpisodeLabel, remainingTime)
    }

    private func joined(_ parts: String?...) -> String? {
        let parts = parts.compactMap { $0?.isEmpty == false ? $0 : nil }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct DetailWatchStatusBadge: View {
    let item: BaseItemDto

    var body: some View {
        if let remaining = remainingUnwatched, remaining > 0 {
            Text("\(remaining)")
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.badgeBackground, in: Capsule(style: .continuous))
                .badgeStyle()
        } else if item.detailIsPlayed {
            Image(systemName: "checkmark")
                .padding(6)
                .background(.badgeBackground, in: Circle())
                .badgeStyle()
        }
    }

    private var remainingUnwatched: Int? {
        guard [.series, .season].contains(item.type) else { return nil }
        if let unplayed = item.userData?.unplayedItemCount {
            return unplayed
        }
        return nil
    }
}

private extension View {
    func badgeStyle() -> some View {
        font(.badge)
            .foregroundStyle(.textPrimary)
            .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            .padding(8)
    }
}
