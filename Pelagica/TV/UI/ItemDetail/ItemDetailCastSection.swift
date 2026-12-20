//
//  ItemDetailCastSection.swift
//  Pelagica
//
//  Cast and related rails for the tvOS detail page.
//

import IdentifiedCollections
import JellyfinAPI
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
            VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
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
            .padding(.bottom, LayoutSpacing.large)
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

    @FocusState private var isFocused: Bool

    var body: some View {
        if let onSelect {
            Button(action: onSelect) {
                DetailCastCardContent(member: member, isFocused: isFocused)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlainActionButtonStyle())
            .focused($isFocused)
            .focusEffectDisabled()
        } else {
            DetailCastCardContent(member: member, isFocused: isFocused)
        }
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
                        VStack(spacing: LayoutSpacing.hairline) {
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
    let items: IdentifiedArrayOf<BaseItemDto>
    let isLoading: Bool
    let errorMessage: String?
    let client: JellyfinClient?
    let onSelectItem: (BaseItemDto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            Divider()

            DetailRelatedHubsContent(
                items: items,
                isLoading: isLoading,
                errorMessage: errorMessage,
                client: client,
                onSelectItem: onSelectItem
            )
        }
        .padding(.horizontal, LayoutMetrics.detailSectionMargin)
        .padding(.bottom, LayoutSpacing.large)
    }
}

// MARK: - Hub section and carousel

struct MediaHubSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
            Text(title)
                .font(.sectionTitle)
                .foregroundStyle(.textPrimary)

            content
        }
    }
}
