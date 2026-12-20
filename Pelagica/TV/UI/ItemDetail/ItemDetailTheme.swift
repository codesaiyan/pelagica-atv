//
//  ItemDetailTheme.swift
//  Pelagica
//
//  The tvOS detail-page look, kept in one place: type, colours, motion,
//  metrics, focus styles and the small shared pieces.
//

import SwiftUI

// MARK: - Typography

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

extension View {
    func mediaArtworkStyle(
        _ style: MediaArtworkStyle = .standard,
        borderColor: Color = Color.primary.opacity(0.08)
    ) -> some View {
        modifier(MediaArtworkStyleModifier(style: style, borderColor: borderColor))
    }
}

// MARK: - Focus styles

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
