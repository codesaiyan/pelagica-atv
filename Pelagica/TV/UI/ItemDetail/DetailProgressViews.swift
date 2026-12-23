//
//  DetailProgressViews.swift
//  Pelagica
//

import SwiftUI

// MARK: - Small shared views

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
    static let versions = "Versions"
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
