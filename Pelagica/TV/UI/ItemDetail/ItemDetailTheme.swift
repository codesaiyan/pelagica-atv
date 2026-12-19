//
//  ItemDetailTheme.swift
//  Pelagica
//
//  Strimr's tvOS detail-page look, kept in one place: type, colours, motion,
//  metrics, focus styles and the small shared pieces.
//

import SwiftUI

// MARK: - Typography

extension Font {
    static var heroTitle: Font {
        .system(size: 56, weight: .bold)
    }

    static var sectionTitle: Font {
        .system(size: 36, weight: .semibold)
    }

    static var tileTitle: Font {
        .system(size: 38, weight: .bold)
    }

    static var rowTitle: Font {
        .system(size: 30, weight: .semibold)
    }

    static var cardTitle: Font {
        .system(size: 24, weight: .medium)
    }

    static var cardMetadata: Font {
        .system(size: 20, weight: .regular)
    }

    static var bodyText: Font {
        .system(size: 26, weight: .regular)
    }

    static var facts: Font {
        .system(size: 24, weight: .regular)
    }

    static var eyebrow: Font {
        .system(size: 18, weight: .semibold)
    }

    static var badge: Font {
        .system(size: 18, weight: .bold)
    }
}

extension View {
    func eyebrowStyle() -> some View {
        font(.eyebrow).tracking(1.2).textCase(.uppercase)
    }
}

// MARK: - Colours

extension ShapeStyle where Self == Color {
    static var textPrimary: Color {
        .white
    }

    static var textSecondary: Color {
        .white.opacity(0.65)
    }

    static var textTertiary: Color {
        .white.opacity(0.45)
    }

    static var selectionAccent: Color {
        .white
    }

    static var surfaceSubtle: Color {
        .white.opacity(0.09)
    }

    static var surfaceRaised: Color {
        .white.opacity(0.14)
    }

    static var strokeSubtle: Color {
        .white.opacity(0.18)
    }

    static var overlayScrim: Color {
        .black.opacity(0.6)
    }

    static var badgeBackground: Color {
        .black.opacity(0.65)
    }

    static var progressTrack: Color {
        .white.opacity(0.25)
    }

    static var progressFill: Color {
        .white
    }
}

// MARK: - Motion

enum Motion {
    static let focus: Animation = .easeOut(duration: 0.12)
    static let focusScale: Animation = .spring(response: 0.35, dampingFraction: 0.85)
    static let crossfade: Animation = .easeInOut(duration: 0.2)
    static let hero: Animation = .easeInOut(duration: 0.24)
    static let panel: Animation = .smooth(duration: 0.3)
    static let heroFocusDelay: Duration = .milliseconds(150)

    private static let fades: [Animation] = [crossfade, hero]

    /// Fades survive Reduce Motion; every other movement is dropped.
    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        guard reduceMotion else { return animation }
        return fades.contains(animation) ? animation : nil
    }
}

// MARK: - Metrics

enum LayoutMetrics {
    static let cardCornerRadius = MediaArtworkMetrics.cornerRadius
    static let detailSectionMargin: CGFloat = 0
    static let chipSpacing: CGFloat = 16
    static let cardLabelSpacing: CGFloat = 20
    static let heroLogoMaxSize = CGSize(width: 480, height: 120)
    static let overlayCornerRadius: CGFloat = 28
    static let castAvatarSize: CGFloat = 176
    static let castCardWidth: CGFloat = castAvatarSize + 24
    static let railVerticalInset: CGFloat = 20

    static func railSpacing(for layout: MediaCarouselLayout) -> CGFloat {
        switch layout {
        case .portrait: 28
        case .landscape: 32
        }
    }

    static func baseCardHeight(for layout: MediaCarouselLayout) -> CGFloat {
        switch layout {
        case .portrait: 320
        case .landscape: 180
        }
    }

    static func cardSize(for layout: MediaCarouselLayout) -> CGSize {
        let height = baseCardHeight(for: layout)
        switch layout {
        case .portrait:
            return CGSize(width: height * 2 / 3, height: height)
        case .landscape:
            return CGSize(width: height * 16 / 9, height: height)
        }
    }
}

enum MediaCarouselLayout {
    case portrait
    case landscape
}

enum MediaArtworkMetrics {
    static let compactCornerRadius: CGFloat = 12
    static let cornerRadius: CGFloat = 14
    static let largeDetailCornerRadius: CGFloat = 24
}

enum MediaArtworkStyle {
    case compact
    case standard
    case largeDetail

    var cornerRadius: CGFloat {
        switch self {
        case .compact: MediaArtworkMetrics.compactCornerRadius
        case .standard: MediaArtworkMetrics.cornerRadius
        case .largeDetail: MediaArtworkMetrics.largeDetailCornerRadius
        }
    }
}

private struct MediaArtworkStyleModifier: ViewModifier {
    let style: MediaArtworkStyle
    let borderColor: Color

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
        content
            .containerShape(shape)
            .clipShape(shape)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(borderColor, lineWidth: 1)
            }
    }
}

extension View {
    func mediaArtworkStyle(
        _ style: MediaArtworkStyle = .standard,
        borderColor: Color = Color.primary.opacity(0.08)
    ) -> some View {
        modifier(MediaArtworkStyleModifier(style: style, borderColor: borderColor))
    }
}

// MARK: - Focus styles

struct CardFocusStyle: ViewModifier {
    static let focusedScale: CGFloat = 1.06

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isFocused: Bool
    var isPressed = false

    func body(content: Content) -> some View {
        content
            .shadow(
                color: .black.opacity(isFocused ? 0.45 : 0),
                radius: isFocused ? 18 : 0,
                y: isFocused ? 8 : 0
            )
            .animation(Motion.focus, value: isFocused)
            .scaleEffect(scale)
            .animation(Motion.animation(Motion.focusScale, reduceMotion: reduceMotion), value: scale)
    }

    private var scale: CGFloat {
        guard !reduceMotion else { return 1 }
        if isPressed { return 0.97 }
        return isFocused ? Self.focusedScale : 1
    }
}

extension View {
    func cardFocusStyle(isFocused: Bool, isPressed: Bool = false) -> some View {
        modifier(CardFocusStyle(isFocused: isFocused, isPressed: isPressed))
    }
}

// MARK: - Buttons and chips

extension View {
    /// Capsule of a selectable option, such as a season: white once selected.
    func chipAppearance(isSelected: Bool, isFocused: Bool = false) -> some View {
        modifier(ChipAppearance(isSelected: isSelected, isFocused: isFocused))
    }
}

private struct ChipAppearance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(.facts.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .foregroundStyle(isSelected ? Color.black : .textPrimary)
            .background(background, in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(isFocused && !reduceMotion ? CardFocusStyle.focusedScale : 1)
            .animation(Motion.animation(Motion.focus, reduceMotion: reduceMotion), value: isFocused)
            .animation(Motion.crossfade, value: isSelected)
    }

    private var background: Color {
        if isSelected { return .white }
        return isFocused ? .white.opacity(0.3) : .surfaceRaised
    }
}

// MARK: - Glass

extension View {
    @ViewBuilder
    func glassSurface(in shape: some Shape = Capsule(style: .continuous)) -> some View {
        if #available(tvOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }

    func overlayPanelSurface(in shape: some Shape) -> some View {
        background(Color.black.opacity(0.5), in: shape)
            .glassSurface(in: shape)
            .shadow(color: .black.opacity(0.35), radius: 30, y: 8)
    }
}

// MARK: - Small shared views

/// Play glyph of the play button, ringed by the resume progress when there is some.
struct PlayProgressIcon: View {
    let progress: Double?
    private let lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            if let progress {
                Circle()
                    .stroke(.primary.opacity(0.25), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        .primary,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            Image(systemName: "play.fill")
                .font(.system(size: 18, weight: .semibold))
        }
        .frame(width: 36, height: 36)
    }
}

struct CardProgressBar: View {
    let progress: Double

    var body: some View {
        Capsule(style: .continuous)
            .fill(.progressTrack)
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule(style: .continuous)
                        .fill(.progressFill)
                        .frame(width: proxy.size.width * min(max(progress, 0), 1))
                }
            }
            .accessibilityElement()
            .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

struct SkeletonLine: View {
    let font: Font
    let fraction: CGFloat

    var body: some View {
        Text(verbatim: " ")
            .font(font)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(.surfaceSubtle)
                        .frame(width: proxy.size.width * fraction, height: proxy.size.height * 0.55)
                        .frame(maxHeight: .infinity)
                }
            }
    }
}

// MARK: - Strings

nonisolated enum DetailStrings {
    static let play = "Play"
    static let resume = "Resume"
    static let done = "Done"
    static let loading = "Loading…"
    static let noTitle = "No Title"
    static let playFromStart = "Play from start"
    static let showDetails = "Show Details"
    static let addFavorite = "Add to Favorites"
    static let removeFavorite = "Remove from Favorites"
    static let markWatched = "Mark as watched"
    static let markUnwatched = "Mark as unwatched"
    static let favoriteErrorTitle = "Favorite action failed"
    static let watchErrorTitle = "Couldn’t Update Watch Status"
    static let castTitle = "Cast"
    static let extrasTitle = "Trailers and extras"
    static let similarTitle = "Similar"
    static let episodesTitle = "Episodes"
    static let seasonTitle = "Season"
    static let episode = "Episode"
    static let loadingSeasons = "Loading seasons…"
    static let noSeasons = "No seasons available."
    static let loadingEpisodes = "Loading episodes…"
    static let noEpisodes = "No episodes for this season."
    static let loadingRelated = "Loading related content…"
    static let noRelated = "No related content found."
    static let inProgress = "In Progress"
    static let upNext = "Up Next"
    static let summaryMore = "More"
    static let off = "Off"
    static let audio = "Audio"
    static let subtitles = "Subtitles"
    static let version = "Version"
    static let automatic = "Automatic"
    static let fileUnavailable = "File unavailable"
    static let communityRating = "Community rating"
    static let criticsRating = "Critics rating"
    static let download = "Download"
    static let removeFromContinueWatching = "Remove from Continue Watching"
    static let manage = "Manage"
    static let addToPlaylist = "Add to Playlist…"

    static func episodeNumber(_ number: Int) -> String {
        "Episode \(number)"
    }

    static func contentRating(_ rating: String) -> String {
        "Rated \(rating)"
    }

    static func seasonProgress(watched: Int, total: Int) -> String {
        "Episodes watched: \(watched) of \(total)"
    }

    static func seasonEpisode(_ season: Int, _ episode: Int) -> String {
        "S\(season) · E\(episode)"
    }

    static func mainContentRating(_ text: String) -> String {
        "Rated \(text)"
    }
}
