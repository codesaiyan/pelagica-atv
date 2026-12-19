//
//  ItemDetailHero.swift
//  Pelagica
//
//  Hero text block from Strimr's tvOS detail page: title logo, facts, ratings
//  and the cut-off summary with its "More" button.
//

import JellyfinAPI
import Nuke
import SwiftUI
import UIKit

/// The title's logo when the server has one, its name otherwise. The name stays
/// until the logo is decoded, so a slow or broken logo never leaves an empty title.
struct TitleLogoView: View {
    let title: String
    let logoURL: URL?
    let maxSize: CGSize
    var alignment: Alignment = .bottomLeading
    /// Sizes the view to the logo itself rather than to `maxSize`, so a wide,
    /// short logo leaves no empty band.
    var hugsLogo = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loaded: (key: String, image: Image)?

    var body: some View {
        ZStack(alignment: alignment) {
            if let image = currentImage {
                logo(image)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                    .transition(.opacity)
            } else {
                Text(title)
                    .font(.heroTitle)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(textAlignment)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: alignment)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isHeader)
        .task(id: cacheKey) { await load() }
    }

    @ViewBuilder
    private func logo(_ image: Image) -> some View {
        let fitted = image.resizable().scaledToFit()
        if hugsLogo {
            FittedLogoLayout(maxSize: maxSize) { fitted }
        } else {
            fitted.frame(maxWidth: maxSize.width, maxHeight: maxSize.height, alignment: alignment)
        }
    }

    private var cacheKey: String? {
        guard let logoURL else { return nil }
        return "\(logoURL.absoluteString)|\(Int(maxSize.width))x\(Int(maxSize.height))"
    }

    private var currentImage: Image? {
        guard let cacheKey else { return nil }
        if let loaded, loaded.key == cacheKey {
            return loaded.image
        }
        return Self.cache[cacheKey]
    }

    private var textAlignment: TextAlignment {
        switch alignment.horizontal {
        case .center: .center
        case .trailing: .trailing
        default: .leading
        }
    }

    private func load() async {
        guard let cacheKey, let logoURL, currentImage == nil,
              let request = ArtworkImage.request(for: logoURL),
              let uiImage = try? await ImagePipeline.shared.image(for: request),
              !Task.isCancelled else { return }
        let image = Image(uiImage: uiImage)
        if Self.cache.count >= 64 {
            Self.cache.removeAll()
        }
        Self.cache[cacheKey] = image
        withAnimation(reduceMotion ? nil : Motion.crossfade) {
            loaded = (cacheKey, image)
        }
    }

    @MainActor private static var cache: [String: Image] = [:]
}

/// Offers the logo its whole box and takes only the size it fits to.
private struct FittedLogoLayout: Layout {
    let maxSize: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(fittingProposal(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: fittingProposal(proposal))
    }

    private func fittingProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: min(proposal.width ?? maxSize.width, maxSize.width), height: maxSize.height)
    }
}

// MARK: - Hero content transition

struct HeroContentTransitionView<Item: Identifiable, Content: View>: View {
    let item: Item
    @ViewBuilder let content: (Item) -> Content

    @State private var displayedItem: Item?
    @State private var isVisible = true
    @State private var verticalOffset: CGFloat = 0

    private let fadeOutDuration: TimeInterval = 0.15
    private let fadeInDuration: TimeInterval = 0.25

    var body: some View {
        // Render the latest item when ids match so same-id metadata refreshes aren't stale.
        content(displayedItem.map { $0.id == item.id ? item : $0 } ?? item)
            .opacity(isVisible ? 1 : 0)
            .offset(y: verticalOffset)
            .task(id: item.id) {
                await transition()
            }
    }

    private func transition() async {
        guard let current = displayedItem, current.id != item.id else {
            displayedItem = item
            withAnimation(.easeOut(duration: fadeInDuration)) {
                isVisible = true
            }
            return
        }

        withAnimation(.easeIn(duration: fadeOutDuration)) {
            isVisible = false
        }
        try? await Task.sleep(for: .seconds(fadeOutDuration))
        guard !Task.isCancelled else { return }

        displayedItem = item
        verticalOffset = 12
        withAnimation(.easeOut(duration: fadeInDuration)) {
            isVisible = true
            verticalOffset = 0
        }
    }
}

struct HeroLines: OptionSet {
    let rawValue: Int

    static let secondaryLabel = HeroLines(rawValue: 1 << 0)
    static let facts = HeroLines(rawValue: 1 << 1)
    static let summary = HeroLines(rawValue: 1 << 2)
}

struct HeightFittingLines<Content: View>: View {
    let lineLimit: Int
    var isEnabled = true
    @ViewBuilder let content: (Int) -> Content

    var body: some View {
        if isEnabled {
            ViewThatFits(in: .vertical) {
                ForEach((1 ... lineLimit).reversed(), id: \.self) { lines in
                    content(lines)
                }
                Color.clear.frame(height: 0)
            }
        } else {
            content(lineLimit)
        }
    }
}

// MARK: - Hero content

struct MediaHeroContentView: View {
    let media: BaseItemDto
    let title: String
    let logoURL: URL?
    let facts: DetailMediaFacts
    let badges: [String]
    let onExpandSummary: ((BaseItemDto) -> Void)?
    var reservedLines: HeroLines = []

    var body: some View {
        HeroContentTransitionView(item: media) { media in
            MediaHeroDetailsView(
                media: media,
                title: title,
                logoURL: logoURL,
                facts: facts,
                badges: badges,
                onExpandSummary: onExpandSummary,
                reservedLines: reservedLines
            )
        }
    }
}

private struct MediaHeroDetailsView: View {
    let media: BaseItemDto
    let title: String
    let logoURL: URL?
    let facts: DetailMediaFacts
    let badges: [String]
    let onExpandSummary: ((BaseItemDto) -> Void)?
    let reservedLines: HeroLines
    private let summaryLineLimit = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TitleLogoView(
                title: title,
                logoURL: logoURL,
                maxSize: LayoutMetrics.heroLogoMaxSize
            )
            .frame(height: LayoutMetrics.heroLogoMaxSize.height, alignment: .bottomLeading)

            if let secondary = media.detailSecondaryLabel, media.type != .movie, media.type != .series {
                Text(secondary)
                    .font(.facts.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
            } else if reservedLines.contains(.secondaryLabel) {
                lineSpacer(font: .facts.weight(.semibold))
            }

            ZStack(alignment: .leading) {
                if reservedLines.contains(.facts) {
                    // A badge is taller than the text, so it sets the room of a line.
                    TechBadge(text: "4K").hidden()
                }
                HStack(spacing: 24) {
                    MediaFactsLine(facts: facts, badges: badges)
                    ratingsLine
                }
            }

            summary
        }
    }

    private func lineSpacer(font: Font) -> some View {
        Text(verbatim: " ")
            .font(font)
            .hidden()
    }

    private var summary: some View {
        HeightFittingLines(lineLimit: summaryLineLimit, isEnabled: false) { summary(lineLimit: $0) }
    }

    @ViewBuilder
    private func summary(lineLimit summaryLineLimit: Int) -> some View {
        if let summary = media.overview, !summary.isEmpty {
            if let onExpandSummary {
                ExpandableHeroSummary(summary: summary, lineLimit: summaryLineLimit) {
                    onExpandSummary(media)
                }
                .frame(minHeight: summaryLineHeight * CGFloat(summaryLineLimit), alignment: .top)
            } else {
                Text(summary)
                    .font(.bodyText)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(summaryLineLimit)
                    .frame(minHeight: summaryLineHeight * CGFloat(summaryLineLimit), alignment: .top)
            }
        } else if reservedLines.contains(.summary) {
            Color.clear
                .frame(height: summaryLineHeight * CGFloat(summaryLineLimit))
        }
    }

    private var summaryLineHeight: CGFloat {
        UIFont.systemFont(ofSize: 26).lineHeight
    }

    @ViewBuilder
    private var ratingsLine: some View {
        if media.communityRating != nil || media.criticRating != nil {
            HStack(spacing: 16) {
                if let community = media.communityRating {
                    DetailRatingLabel(kind: .community(Double(community)))
                }
                if let critics = media.criticRating {
                    DetailRatingLabel(kind: .critics(Double(critics)))
                }
            }
            .font(.facts)
            .foregroundStyle(.textSecondary)
        }
    }
}

/// A summary that becomes focusable once it no longer fits its lines, with a
/// "More" hint opening it in full.
private struct ExpandableHeroSummary: View {
    let summary: String
    let lineLimit: Int
    let onExpand: () -> Void

    @State private var visibleHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        Button(action: onExpand) {
            HStack(alignment: .lastTextBaseline, spacing: 16) {
                Text(summary)
                    .font(.bodyText)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(lineLimit)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
                    .background(alignment: .topLeading) {
                        Text(summary)
                            .font(.bodyText)
                            .fixedSize(horizontal: false, vertical: true)
                            .hidden()
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { fullHeight = $0 }
                    }

                Text(DetailStrings.summaryMore)
                    .eyebrowStyle()
                    .foregroundStyle(.textPrimary)
                    .opacity(isTruncated ? 1 : 0)
            }
        }
        .buttonStyle(HeroSummaryButtonStyle())
        .disabled(!isTruncated)
    }

    private var isTruncated: Bool {
        fullHeight > visibleHeight + 1
    }
}

private struct HeroSummaryButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let inset: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(inset)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.surfaceRaised)
                    .opacity(isFocused ? 1 : 0)
            }
            .padding(-inset)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: isFocused)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Facts, badges and ratings

struct MediaFactsLine: View {
    let facts: DetailMediaFacts
    var badges: [String] = []

    var body: some View {
        if !facts.isEmpty || !badges.isEmpty {
            HStack(spacing: 14) {
                if !facts.tokens.isEmpty {
                    Text(facts.tokens.joined(separator: " · "))
                        .font(.facts)
                        .foregroundStyle(.textSecondary)
                        .lineLimit(1)
                }
                if let contentRating = facts.contentRating {
                    ContentRatingBadge(text: contentRating)
                }
                ForEach(badges, id: \.self) { badge in
                    TechBadge(text: badge)
                }
            }
        }
    }
}

struct ContentRatingBadge: View {
    let text: String

    var body: some View {
        OutlinedBadge(text: text)
            .accessibilityLabel(Text(DetailStrings.contentRating(text)))
    }
}

struct TechBadge: View {
    let text: String

    var body: some View {
        OutlinedBadge(text: text)
    }
}

private struct OutlinedBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.badge)
            .foregroundStyle(.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(.strokeSubtle, lineWidth: 1)
            }
    }
}

struct DetailRatingLabel: View {
    enum Kind {
        case community(Double)
        case critics(Double)
    }

    let kind: Kind
    var iconHeight: CGFloat = 18

    var body: some View {
        HStack(spacing: 6) {
            icon
            Text(verbatim: formattedValue)
                .fontWeight(.medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityLabel))
    }

    @ViewBuilder
    private var icon: some View {
        switch kind {
        case .community:
            Image(systemName: "star.fill")
                .foregroundStyle(.yellow)
                .font(.system(size: iconHeight))
        case let .critics(value):
            let fresh = value >= 60
            Image(fresh ? "RatingTomatoFresh" : "RatingTomatoRotten")
                .resizable()
                .scaledToFit()
                .frame(height: iconHeight)
        }
    }

    private var formattedValue: String {
        switch kind {
        case let .community(value):
            String(format: "%.1f", value)
        case let .critics(value):
            String(format: "%.0f%%", value)
        }
    }

    private var accessibilityLabel: String {
        switch kind {
        case let .community(value):
            "\(DetailStrings.communityRating), \(formattedValue)"
        case let .critics(value):
            "\(DetailStrings.criticsRating), \(formattedValue)"
        }
    }
}

