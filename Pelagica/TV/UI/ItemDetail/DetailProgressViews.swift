//
//  DetailProgressViews.swift
//  Pelagica
//

import SwiftUI

// MARK: - Small shared views

/// Play glyph of the play button, ringed by the resume progress when there is some.
struct PlayProgressIcon: View {
    let progress: Double?
    private let lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            if let progress {
                AnyShape(.circle)
                    .stroke(.primary.opacity(0.25), lineWidth: lineWidth)
                AnyShape(.circle)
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
                Canvas { context, size in
                    let width = size.width * min(max(progress, 0), 1)
                    context.fill(
                        Capsule(style: .continuous).path(
                            in: CGRect(x: 0, y: 0, width: width, height: size.height)
                        ),
                        with: .color(.progressFill)
                    )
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
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.surfaceSubtle)
                    .scaleEffect(x: fraction, y: 0.55, anchor: .leading)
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
