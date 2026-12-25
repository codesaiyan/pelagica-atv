//
//  PelagicaTheme.swift
//  Pelagica
//
//  The home look: one place for sizes, gaps and colours, so the hero, the rows
//  and the cards never disagree. Values follow the "Posters" cards at the
//  small display size, with the default (medium) hero logo and text.
//

import JellyfinAPI
import SwiftUI

enum PelagicaTheme {
    // MARK: - Screen

    /// Horizontal edge inset, added to the tvOS safe area. The home aligns to
    /// the safe-area edge: no extra inset.
    static let screenInset: CGFloat = 0

    // MARK: - Hero

    /// Medium logo box.
    static let heroLogoWidth: CGFloat = 496
    static let heroLogoHeight: CGFloat = 160
    static let heroLogoMaxHeight: CGFloat = 360
    /// The details column sits this far above the bottom edge.
    /// Hero content bottom inset. The dots drop 40 pt below the column
    /// with `heroPagingDotsDrop`, leaving them 212 pt from the screen bottom.
    static let heroBottomInset: CGFloat = 252
    static let heroPagingDotsDrop: CGFloat = 40
    static let heroPagingDotsTopPadding: CGFloat = 10
    /// How far the first row is pulled up so it peeks under the paging dots.
    static let heroRowOverlap: CGFloat = 132
    static let heroColumnSpacing: CGFloat = 12
    static let heroColumnWidth: CGFloat = 900
    static let heroTitleSize: CGFloat = 64
    static let heroMetadataSize: CGFloat = 23
    static let heroDescriptionSize: CGFloat = 24
    static let heroDescriptionLineSpacing: CGFloat = 3
    static let heroDescriptionLines = 3
    /// Hero copy is capped at the logo width, so it wraps in a narrow column.
    static let heroDescriptionWidth: CGFloat = 496
    static let heroTitleWidth: CGFloat = 496
    /// Room under the logo wordmark.
    static let heroTitleBottomPadding: CGFloat = 14
    /// Hero pills: 70 pt tall, 30 pt side padding, 24 pt apart, 1.06 lift on focus.
    static let heroPillHeight: CGFloat = 70
    static let heroPillHorizontalPadding: CGFloat = 30
    static let heroPillGlyphSize: CGFloat = 30
    static let heroPillSpacing: CGFloat = 24
    /// Extra room above the pills, on top of the column spacing (16).
    static let heroPillsTopPadding: CGFloat = 16
    /// The ratings row sits in a 36 pt box.
    static let heroRatingsHeight: CGFloat = 36
    static let heroPillFocusScale: CGFloat = 1.06

    // MARK: - Showcase

    /// Medium showcase logo box.
    static let showcaseLogoWidth: CGFloat = 440
    static let showcaseLogoHeight: CGFloat = 124
    static let showcaseTopInset: CGFloat = 150
    static let showcaseDetailsWidth: CGFloat = 820
    /// Showcase column: 900 pt wide, copy capped at 820 pt.
    static let showcaseColumnWidth: CGFloat = 900
    static let showcaseDescriptionWidth: CGFloat = 820
    /// Clear space between the last copy line and the focused row's top.
    static let showcaseColumnGap: CGFloat = 40
    /// Width of the showcase artwork: full screen width.
    static let showcaseArtWidthFraction: CGFloat = 1.0

    // MARK: - Paging dots

    static let dotSize: CGFloat = 10
    static let dotSpacing: CGFloat = 12
    static let activeDotWidth: CGFloat = 30

    // MARK: - Rows

    /// Space between the hero's paging dots and the first row.
    static let rowsBottomPeek: CGFloat = 96
    static let rowSpacing: CGFloat = 16
    /// How much closer a row's heading sits to its cards.
    static let rowTitleTightening: CGFloat = 22
    static let rowHeadingSize: CGFloat = 30
    /// The fade band ends this far above the active row's title.
    static let rowTitleLift: CGFloat = 20
    static let leavingRowTuck: CGFloat = 110
    static let rowMaskFade: CGFloat = 24
    static let rowAnimation: Animation = .spring(response: 0.4, dampingFraction: 1)

    // MARK: - Cards (poster style, small display size)

    /// Small display size is 0.85 of the standard card.
    static let sizeScale: CGFloat = 0.85
    /// Medium poster: 320 pt tall at 2:3.
    static let posterWidth: CGFloat = 320 * 2.0 / 3.0
    static let posterAspectRatio: CGFloat = 2.0 / 3.0
    static let landscapeWidth: CGFloat = 480 * sizeScale
    static let landscapeAspectRatio: CGFloat = 16.0 / 9.0
    /// Continue Watching grid: 5 cards across with 40 pt gaps.
    /// 2·80 + 5·320 + 4·40 = 1920.
    static let continueWatchingWidth: CGFloat = 320
    /// Gap between card artwork, from the same grid.
    static let cardSpacing: CGFloat = 40
    static let cardCornerRadius: CGFloat = 16
    static let landscapeCornerRadius: CGFloat = 18
    static let cardFocusScale: CGFloat = 1.07

    // MARK: - Card focus ring

    static let cardFocusRingColor = Color(red: 0x00 / 255, green: 0xE5 / 255, blue: 0xFF / 255)
    static let cardFocusRingWidth: CGFloat = 6
    /// Gap between the card edge and the ring's inner edge.
    static let cardFocusRingGap: CGFloat = 5
    /// Outer distance of the ring from the card edge.
    static let cardFocusRingOutset: CGFloat = cardFocusRingWidth + cardFocusRingGap
    static let cardFocusRingHaloRadius: CGFloat = 16
    static let cardFocusRingHaloOpacity: Double = 0.5
    static let cardFocusRingCoreGlowRadius: CGFloat = 4
    static let cardFocusRingCoreGlowOpacity: Double = 0.9
    static let cardFocusRingMidGlowRadius: CGFloat = 8
    static let cardFocusRingMidGlowOpacity: Double = 0.65

    // MARK: - Skeleton

    /// Green highlight that sweeps across loading placeholders.
    static let skeletonShimmer = Color(red: 0.19, green: 0.78, blue: 0.35)

    // MARK: - Watched badge

    static let watchedBadgeSize: CGFloat = 36
    static let watchedBadgeInset: CGFloat = 14
    static let watchedGreen = Color(red: 0.19, green: 0.78, blue: 0.35)

    // MARK: - Top navigation

    /// From the screen edge, since the bar ignores the top safe area.
    static let topBarTopMargin: CGFloat = 40
    /// Hide motion: fade out and rise 12 pt over 0.22 s.
    static let topBarHiddenOffset: CGFloat = 12
    static let topBarAnimation: Animation = .easeInOut(duration: 0.22)
    /// Where page content starts under the bar: top margin + panel height.
    static let topBarContentTopInset: CGFloat = topBarTopMargin + topBarPanelHeight
    /// Sizes: 36 pt content in an 8 pt item padding, and 8 pt panel padding.
    static let topBarItemHeight: CGFloat = 36
    static let topBarItemPadding: CGFloat = 8
    static let topBarPanelInset: CGFloat = 8
    static let topBarPanelHeight: CGFloat = topBarItemHeight + 2 * topBarItemPadding + 2 * topBarPanelInset
    static let topBarPanelRadius: CGFloat = topBarPanelHeight / 2
    static let topBarItemHorizontalPadding: CGFloat = 12
    static let topBarIconHorizontalPadding: CGFloat = 8
    static let topBarAvatarSize: CGFloat = 32
    /// The selected item uses the same accent as the card focus ring.
    static let topBarSelectionColor = cardFocusRingColor
    static let topBarSelectedFillOpacity: Double = 0.20
    static let topBarScrimOpacity: Double = 0.08
    static let topBarSolidFillOpacity: Double = 0.72
    static let topBarBorderOpacity: Double = 0.10
}
