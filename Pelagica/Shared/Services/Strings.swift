//
//  Strings.swift
//  Pelagica
//
//  Every piece of visible text lives here, in English.
//

import Foundation

nonisolated enum Strings {
    enum Common {
        static let back = "Back"
        static let cancel = "Cancel"
        static let close = "Close"
        static func endsAt(_ date: Any) -> String {
            "Ends at \(date)"
        }
        static func episodeCount(_ count: Int) -> String {
            count == 1 ? "\(count) Episode" : "\(count) Episodes"
        }
        static let loading = "Loading..."
        static let noTitle = "No Title"
        static let resume = "Resume"
        static let search = "Search"
        static func seasonCount(_ count: Int) -> String {
            count == 1 ? "\(count) Season" : "\(count) Seasons"
        }
        static let subtitles = "Subtitles"
    }

    enum Home {
        static let continueWatching = "Continue Watching"
        static let details = "Details"
        static let play = "Watch Now"
        static let playNow = "Play"
        static let watchlist = "Watchlist"
        static let inWatchlist = "In Watchlist"
        static let previousSlide = "Previous"
        static let nextSlide = "Next"
        static let seeAll = "See All"
        static func progressWatched(_ percent: Any) -> String {
            "\(percent)% watched"
        }
        static func timeRemaining(_ time: Any) -> String {
            "\(time) left"
        }
        static let title = "Home"
    }

    enum Item {
        static let audio = "Audio"
        static let birthPlace = "Birth Place"
        static let born = "Born"
        static let castAndCrew = "Cast and Crew"
        static let defaultValue = "Default"
        static let died = "Died"
        static let episodes = "Episodes"
        static let favorite = "Favorite"
        static let filmography = "Filmography"
        static let markAsPlayed = "Mark as watched"
        static let markAsUnplayed = "Mark as unwatched"
        static let moreLikeThis = "More Like This"
        static let overview = "Overview"
        static let play = "Play"
        static func playEpisode(_ season: Any, _ episode: Any) -> String {
            "Play S\(season) E\(episode)"
        }
        static func seasonEpisode(_ season: Any, _ episode: Any) -> String {
            "S\(season) E\(episode)"
        }
        static let subtitle = "Subtitle"
        static let unfavorite = "Unfavorite"
        static let unknownItem = "Item"
        static let versions = "Versions"
        static let unknownLibrary = "Library"
    }

    enum Library {
        static let filter = "Filter"
        static let filterInProgress = "In Progress"
        static let filterUnwatched = "Unwatched"
        static let filterWatched = "Watched"
        static let loadItemsError = "Couldn't load items."
        static let noItemsDescription = "There are no items in this library."
        static let noItemsTitle = "No items found"
    }

    enum Live {
        static let filterAll = "All"
    }

    enum Login {
        static let connect = "Connect to Server"
        static let connecting = "Connecting..."
        static let couldNotFindServer = "Could not find a Jellyfin server at that address."
        static let discoveredServers = "Servers on your network"
        static let enterManually = "Enter a server address manually"
        static let invalidCredentials = "Invalid username or password"
        static let loggingIn = "Logging in..."
        static let login = "Login"
        static let password = "Password"
        static let quickConnectFailed = "Quick Connect failed. Please try again."
        static func quickConnectQrInstructions(_ server: Any) -> String {
            "Scan this QR code and authorize or go to \(server) on your phone or computer, " +
                "sign in, and enter this code manually."
        }
        static let serverAddress = "Server Address"
        static let signInWithPassword = "Sign in with username & password"
        static let signInWithQuickConnect = "Sign in with Quick Connect"
        static let useDifferentServer = "Use a different server"
        static let username = "Username"
    }

    enum Player {
        static let audiotracks = "Audio Tracks"
        static let buffering = "Buffering"
        static let nextEpisode = "Next Episode"
        static let off = "Off"
        static let playbackinfo = "Stats"
        static let statsTitle = "Stats for Nerds"
        static let playbackdecodeerrorfailed = "This video could not be played on your device."
        static let restart = "Restart"
        static let secondaryOff = "Secondary: Off"
        static let secondaryTracks = "Secondary Subtitles"
        static let skipcommercial = "Skip Commercial"
        static let skipintro = "Skip Intro"
        static let skipoutro = "Skip Outro"
        static let skiprecap = "Skip Recap"
        static let unknown = "Unknown"
        static let upNext = "Up Next"
        static func chipAudio(_ track: Any) -> String {
            "Audio: \(track)"
        }
        static func chipSubtitles(_ track: Any) -> String {
            "Subtitles: \(track)"
        }
        static func chipSecondary(_ track: Any) -> String {
            "Secondary: \(track)"
        }
        static let chipSubtitlesOff = "Subtitles: Off"
        static let upscalingOn = "Upscaling: On"
        static let upscalingOff = "Upscaling: Off"
        static let subtitleDeleteConfirm = "Delete"
        static let subtitleDeleteDeleting = "Deleting subtitle..."
        static let subtitleDeleteFailed = "Could not delete the subtitle. You may not have permission."
        static let subtitleDeleteHint = "Hold to delete"
        static let subtitleDeleteTitle = "Delete this subtitle?"
        static let subtitleSearchDownloadFailed = "Could not download this subtitle. Please try another one."
        static let subtitleSearchDownloading = "Downloading subtitle..."
        static let subtitleSearchDownloadPending =
            "The download is taking longer than expected. The server may still be fetching it on a " +
            "slow connection. Wait a moment, then tap Try again."
        static let subtitleSearchError =
            "Subtitle search failed. The server may not have a subtitle provider installed."
        static let subtitleSearchExactMatch = "Exact match"
        static let subtitleSearchNoResults = "No subtitles found"
        static let subtitleSearchNoResultsHint = "Your server may need a subtitle provider configured."
        static let subtitleSearchOnline = "Search online..."
        static let subtitleSearchTitle = "Search subtitles"
        static let subtitleSearchTryAgain = "Try again"
    }

    enum Profiles {
        static let addProfile = "Add Profile"
        static let backToProfiles = "Back to Profiles"
        static func couldntReachServer(_ server: Any) -> String {
            "Couldn't reach \(server)."
        }
        static let removeProfile = "Remove Profile"
        static let switchProfile = "Switch Profile"
        static let whoIsWatching = "Who's watching?"
    }

    enum Search {
        static let errorOccurredWhileSearching = "An error occurred while searching."
        static let noResults = "No results found"
        static let noResultsDescription = "Try adjusting your search or filter to find what you're looking for."
        static let prompt = "Search your library"
        static let promptHint = "Type to search..."
    }

    enum Favorites {
        static let title = "Favorites"
        static let movies = "Movies"
        static let shows = "Shows"
    }

    enum Settings {
        static let aboutSectionTitle = "About"
        static let accountSectionTitle = "Account"
        static let attributionsTitle = "Attributions"
        static func configurationNotice(_ url: Any) -> String {
            "Pelagica can be configured through the web or desktop app. Learn more at \(url)"
        }
        static let large = "Large"
        static let medium = "Medium"
        static let openSourceLicensesTitle = "Open Source Licenses"
        static let playback = "Playback"
        static let dolbyVisionOnHDR10Title = "Dolby Vision on HDR10 Displays"
        static let dolbyVisionOnHDR10Off = "Off"
        static let dolbyVisionOnHDR10On = "On"
        static let dolbyVisionOnHDR10PlusFirst = "HDR10+ First"
        static let dolbyVisionOnHDR10Subtitle =
            "Experimental. Applies Dolby Vision's per-frame data on this device instead of sending " +
            "the panel the static HDR10 layer. HDR10+ First keeps a file's own HDR10+ on TVs that " +
            "support it. Turn it off if colors look wrong."
        static let enhancedUpscalingTitle = "Enhanced Upscaling"
        static let enhancedUpscalingOff = "Off"
        static let enhancedUpscalingOn = "On"
        static let enhancedUpscalingWithAnimation = "On + Animation"
        static let enhancedUpscalingSubtitle =
            "Sharpens video below 1080p before it reaches the screen. SD uses on-device machine " +
            "learning, 720p a Lanczos scaler that keeps fine detail. 1080p, HDR and Dolby Vision " +
            "play as before. Titles that use it play through the software player, so Dolby Atmos " +
            "is decoded on the device, height channels included, and grainy film can look grainier. " +
            "With \"On + Animation\", animated titles use a scaler made for drawn lines instead, " +
            "which also sharpens 1080p."
        static let animationStyleTitle = "Animation Style"
        static let animationStyleSharp = "Sharp"
        static let animationStyleSoft = "Soft"
        static let animationStyleNatural = "Natural"
        static let animationStyleSubtitle =
            "How animated titles look when upscaling includes animation. Sharp cleans up blur and " +
            "compression and draws lines darker, which suits most anime. Soft is gentler, for clean " +
            "720p sources. Natural only sharpens and keeps film grain and painted texture. " +
            "A device that cannot keep up steps down by itself."
        static let fullHDUpscalingTitle = "Upscale 1080p"
        static let fullHDUpscalingSubtitle =
            "Scales 1080p video to your display's resolution with Lanczos, sharper than the " +
            "system's own scaling. Those titles play in the software player."
        static let deinterlaceDecombTitle = "Decomb Interlaced Video"
        static let deinterlaceDecombSubtitle =
            "Interlaced shows that were filmed as whole pictures, like news, studio shows and " +
            "many series, keep their full detail instead of being softened."
        static let scrubPreview = "Scrub Preview"
        static let scrubPreviewSubtitle = "Show a thumbnail of the frame while scrubbing"
        static let serverTrickplay = "Server Trickplay Images"
        static let serverTrickplaySubtitle =
            "Use the server's pre-generated scrub thumbnails when available. " +
            "Otherwise decode the frames on this device."
        static func pelagicaLicenseNotice(_ license: Any, _ url: Any) -> String {
            "Pelagica is free software licensed under the \(license). Source code: \(url)"
        }
        static let season = "Season"
        static let size = "Size"
        static let small = "Small"
        static let subtitleBackground = "Background"
        static let subtitleBackgroundNone = "None"
        static let subtitleBackgroundOpaque = "Opaque"
        static let subtitleBackgroundTranslucent = "Translucent"
        static let subtitleBold = "Bold Text"
        static let subtitleColor = "Text Color"
        static let subtitleColorCyan = "Cyan"
        static let subtitleColorGray = "Gray"
        static let subtitleColorGreen = "Green"
        static let subtitleColorWhite = "White"
        static let subtitleColorYellow = "Yellow"
        static let subtitleEdge = "Edge Style"
        static let subtitleEdgeDropShadow = "Drop Shadow"
        static let subtitleEdgeNone = "None"
        static let subtitleEdgeOutline = "Outline"
        static let subtitleEdgeOutlineShadow = "Outline and Shadow"
        static let subtitleFont = "Font"
        static let subtitleFontMonospace = "Monospace"
        static let subtitleFontRounded = "Rounded"
        static let subtitleFontSerif = "Serif"
        static let subtitleFontTypewriter = "Typewriter"
        static let subtitlePreviewText = "The quick brown fox jumps over the lazy dog."
        static let subtitleSizeLarger = "Larger"
        static let subtitleSizeSmaller = "Smaller"
        static let subtitleStyleDescription =
            "Applies to text subtitles such as SubRip and WebVTT, " +
            "and syncs to your other Pelagica devices."
        static let subtitleStyleReset = "Reset"
        static let title = "Settings"
        static let tmdbAttribution = "This product uses the TMDB API but is not endorsed or certified by TMDB."
        static let versionLabel = "Pelagica Version"
        static let xlarge = "Extra Large"
    }

    enum Sidebar {
        static let appIcon = "App Icon"
        static let appIconClassic = "Classic"
        static let appIconClassicLight = "Classic Light"
        static let appIconPride = "Pride"
        static let logout = "Logout"
        static let selectLanguage = "Select language"
        static let system = "System"
        static let unknownUser = "Unknown User"
    }
}
