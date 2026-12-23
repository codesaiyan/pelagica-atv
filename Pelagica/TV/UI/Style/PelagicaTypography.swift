//
//  PelagicaTypography.swift
//  Pelagica
//
//  One place for every font in the app. tvOS 26 has no user text-size setting
//  and its built-in text styles are coarse (76, 57, 48, 38, 31, 29, 25, 23 pt),
//  so these named tokens hold the 10-foot design scale. When tvOS text styles
//  fit, only this file changes.
//

import SwiftUI

extension Font {
    // MARK: - Screen and headings

    /// Screen titles, such as "Settings" or a library name.
    static var screenTitle: Font { .system(size: 40, weight: .bold) }
    /// Large section headings, such as a person or profile name.
    static var screenHeading: Font { .system(size: 34, weight: .bold) }
    /// Profile picker prompt.
    static var screenHeadingSemibold: Font { .system(size: 34, weight: .semibold) }
    /// Full-screen sheet titles.
    static var sheetTitle: Font { .system(size: 48, weight: .bold) }
    static var heroTitle: Font { .system(size: 56, weight: .bold) }
    static var sectionTitle: Font { .system(size: 36, weight: .semibold) }
    static var tileTitle: Font { .system(size: 38, weight: .bold) }
    static var rowTitle: Font { .system(size: 30, weight: .semibold) }
    /// Home row headings.
    static var rowHeading: Font { .system(size: 30, weight: .bold) }
    /// Top navigation labels.
    static var topBarItem: Font { .system(size: 24, weight: .semibold) }

    // MARK: - Text

    /// Buttons, picker rows, empty states and prompts.
    static var heading: Font { .system(size: 28, weight: .semibold) }
    static var subheading: Font { .system(size: 26, weight: .semibold) }
    static var inputText: Font { .system(size: 28, weight: .regular) }
    static var bodyText: Font { .system(size: 26, weight: .regular) }
    static var bodyRegular: Font { .system(size: 24, weight: .regular) }
    static var facts: Font { .system(size: 24, weight: .regular) }
    static var cardTitle: Font { .system(size: 24, weight: .medium) }
    static var sectionLabel: Font { .system(size: 24, weight: .semibold) }
    static var calloutText: Font { .system(size: 22, weight: .regular) }
    static var noticeText: Font { .system(size: 22, weight: .medium) }
    static var cardMetadata: Font { .system(size: 20, weight: .regular) }
    static var bodySmall: Font { .system(size: 20, weight: .regular) }
    static var labelSmall: Font { .system(size: 20, weight: .medium) }
    static var eyebrow: Font { .system(size: 18, weight: .semibold) }
    static var badge: Font { .system(size: 18, weight: .bold) }

    // MARK: - Numbers and code

    static var timecode: Font { .system(size: 22, weight: .medium).monospacedDigit() }
    /// Player timeline labels, in the system player style.
    static var playerTimecode: Font { .system(size: 24, weight: .semibold).monospacedDigit() }
    static var timecodeLarge: Font { .system(size: 26, weight: .semibold).monospacedDigit() }
    static var metricValue: Font { .system(size: 17, weight: .medium).monospacedDigit() }
    static var microBadge: Font { .system(size: 15, weight: .bold) }
    static var code: Font { .system(size: 20).monospaced() }
    static var codeLarge: Font { .system(size: 64, weight: .bold).monospaced() }

    // MARK: - Player chrome

    /// Player title header in the top-left corner.
    static var playerTitleHeader: Font { .system(size: 48, weight: .semibold) }
    /// Second line under the player title header.
    static var playerTitleSubtitle: Font { .system(size: 29, weight: .regular) }
    /// Transport chip glyph and revealed label, and track menu rows.
    static var playerChipLabel: Font { .system(size: 31, weight: .regular) }
    /// Floating player pill label, such as Skip Intro or Next Episode.
    static var playerPillLabel: Font { .system(size: 29, weight: .semibold) }
    /// Episode metadata line above the floating next-episode pill.
    static var playerPillMetadata: Font { .system(size: 25, weight: .medium) }
    /// Elapsed and remaining clocks in the transport time row.
    static var playerTimeRow: Font { .system(size: 31, weight: .medium).monospacedDigit() }
    /// Seek readout beside the timeline.
    static var playerReadout: Font { .system(size: 31, weight: .regular) }
    /// Clock shown when no scrub preview frame is available.
    static var playerScrubClockLarge: Font { .system(size: 56, weight: .medium).monospacedDigit() }
    /// Clock under the scrub preview card.
    static var playerScrubClockCard: Font { .system(size: 22, weight: .semibold).monospacedDigit() }
    /// Device clock in the player's top-right corner.
    static var playerClock: Font { .system(size: 48, weight: .semibold).monospacedDigit() }
    /// Player dialog titles, such as subtitle search and delete prompts.
    static var playerPanelTitle: Font { .system(size: 48, weight: .semibold) }
    /// Body text inside player dialogs, such as search results and prompt buttons.
    static var playerPanelBody: Font { .system(size: 29, weight: .regular) }
    static var playerPanelBodyBold: Font { .system(size: 29, weight: .bold) }
    static var playerPanelBodySemibold: Font { .system(size: 29, weight: .semibold) }
    /// Secondary lines inside player dialogs.
    static var playerPanelCaption: Font { .system(size: 23, weight: .regular) }
    static var playerPanelCaptionSemibold: Font { .system(size: 23, weight: .semibold) }
    /// Trailing row hints in the player track menu, such as "Hold to delete".
    static var playerPanelHint: Font { .system(size: 23, weight: .regular) }
    /// Active-row checkmark in the player track menu.
    static var playerPanelCheckmark: Font { .system(size: 25, weight: .bold) }
    /// Playback info panel title.
    static var playerStatsTitle: Font { .system(size: 48, weight: .bold) }
    /// Playback info panel section headings.
    static var playerStatsSection: Font { .system(size: 25, weight: .semibold) }
    /// Playback info panel row labels and values.
    static var playerStatsRow: Font { .system(size: 25, weight: .regular) }

    // MARK: - Icons

    static var iconDisplay: Font { .system(size: 80, weight: .semibold) }
    static var iconLarge: Font { .system(size: 64) }
    static var iconLargeSemibold: Font { .system(size: 64, weight: .semibold) }
    static var iconExtraLarge: Font { .system(size: 56, weight: .semibold) }
    static var noticeIcon: Font { .system(size: 32) }
    /// Glyphs of the round glass buttons in the player controls.
    static var playerControlIcon: Font { .system(size: 28, weight: .semibold) }
    static var iconMedium: Font { .system(size: 22, weight: .semibold) }
    static var iconSmall: Font { .system(size: 18, weight: .semibold) }
    /// Fold marker chevron that hints at more content below.
    static var scrollHint: Font { .system(size: 34, weight: .semibold) }

    /// For glyphs sized from layout math, such as a centered placeholder or a badge check.
    static func icon(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
