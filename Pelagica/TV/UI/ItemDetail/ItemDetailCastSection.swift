//
//  ItemDetailCastSection.swift
//  Pelagica
//
//  Cast and related rails for the tvOS detail page.
//

import IdentifiedCollections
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
        ScrollView(.horizontal) {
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
        .scrollIndicators(.hidden)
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
            Button(action: onSelect) {
                content
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlainActionButtonStyle())
            .focused($isFocused)
            .focusEffectDisabled()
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
        AnyShape(.circle)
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
            .clipShape(.circle)
            .overlay {
                AnyShape(.circle)
                    .stroke(Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255), lineWidth: 5)
                    .opacity(isFocused ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(.easeInOut(duration: 0.15), value: isFocused)
            }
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
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(0 ..< 8, id: \.self) { _ in
                    VStack(spacing: LayoutMetrics.cardLabelSpacing) {
                        AnyShape(.circle)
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
        .scrollIndicators(.hidden)
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(DetailStrings.loading))
    }
}

// MARK: - Related hubs

struct DetailRelatedHubsSection: View {
    @Environment(\.displayScale) private var displayScale

    let items: IdentifiedArrayOf<BaseItemDto>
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
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                            ForEach(items) { item in
                                PosterCard(
                                    item: item,
                                    client: client,
                                    displayScale: displayScale,
                                    onFocus: { _ in },
                                    onSelect: onSelectItem
                                )
                            }
                        }
                        .padding(.vertical, 12)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .focusSection()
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
