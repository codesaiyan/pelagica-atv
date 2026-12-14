//
//  SubtitleStyle.swift
//  Pelagica
//

import Foundation
import SwiftUI

struct SubtitleStyle: Codable, Hashable {
    enum TextSize: String, Codable, CaseIterable {
        case smaller, small, normal, large, larger, extraLarge
    }

    enum Font: String, Codable, CaseIterable {
        case standard, rounded, serif, typewriter, monospace
    }

    enum TextColor: String, Codable, CaseIterable {
        case white, yellow, cyan, green, gray
    }

    enum Edge: String, Codable, CaseIterable {
        case none, outline, dropShadow, outlineAndShadow
    }

    enum Background: String, Codable, CaseIterable {
        case none, translucent, opaque
    }

    var textSize: TextSize = .normal
    var font: Font = .standard
    var isBold = true
    var textColor: TextColor = .white
    var edge: Edge = .outlineAndShadow
    var background: Background = .none

    static let `default` = SubtitleStyle()

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        textSize = (try? container.decode(TextSize.self, forKey: .textSize)) ?? .normal
        font = (try? container.decode(Font.self, forKey: .font)) ?? .standard
        isBold = (try? container.decode(Bool.self, forKey: .isBold)) ?? true
        textColor = (try? container.decode(TextColor.self, forKey: .textColor)) ?? .white
        edge = (try? container.decode(Edge.self, forKey: .edge)) ?? .outlineAndShadow
        background = (try? container.decode(Background.self, forKey: .background)) ?? .none
    }

    // MARK: - Rendering

    var pointSize: CGFloat {
        switch textSize {
        case .smaller: 34
        case .small: 40
        case .normal: 46
        case .large: 54
        case .larger: 62
        case .extraLarge: 72
        }
    }

    var color: Color {
        let rgb = textColor.rgb
        return Color(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }

    var backgroundColor: Color {
        switch background {
        case .none: .clear
        case .translucent: .black.opacity(0.55)
        case .opaque: .black
        }
    }

    var shadowColor: Color {
        edge == .none ? .clear : .black.opacity(0.85)
    }

    var shadowRadius: CGFloat {
        switch edge {
        case .none: 0
        case .outline: 2
        case .dropShadow: 5
        case .outlineAndShadow: 3
        }
    }
}

extension SubtitleStyle.TextSize {
    var label: String {
        switch self {
        case .smaller: Strings.Settings.subtitleSizeSmaller
        case .small: Strings.Settings.small
        case .normal: Strings.Settings.medium
        case .large: Strings.Settings.large
        case .larger: Strings.Settings.subtitleSizeLarger
        case .extraLarge: Strings.Settings.xlarge
        }
    }
}

extension SubtitleStyle.Font {
    var familyName: String {
        switch self {
        case .standard: "Helvetica Neue"
        case .rounded: "Avenir Next"
        case .serif: "Georgia"
        case .typewriter: "American Typewriter"
        case .monospace: "Menlo"
        }
    }

    var label: String {
        switch self {
        case .standard: Strings.Item.defaultValue
        case .rounded: Strings.Settings.subtitleFontRounded
        case .serif: Strings.Settings.subtitleFontSerif
        case .typewriter: Strings.Settings.subtitleFontTypewriter
        case .monospace: Strings.Settings.subtitleFontMonospace
        }
    }
}

extension SubtitleStyle.TextColor {
    var rgb: Int {
        switch self {
        case .white: 0xFFFFFF
        case .yellow: 0xFFEB3B
        case .cyan: 0x4DD0E1
        case .green: 0x9CCC65
        case .gray: 0xBDBDBD
        }
    }

    var label: String {
        switch self {
        case .white: Strings.Settings.subtitleColorWhite
        case .yellow: Strings.Settings.subtitleColorYellow
        case .cyan: Strings.Settings.subtitleColorCyan
        case .green: Strings.Settings.subtitleColorGreen
        case .gray: Strings.Settings.subtitleColorGray
        }
    }
}

extension SubtitleStyle.Edge {
    var label: String {
        switch self {
        case .none: Strings.Settings.subtitleEdgeNone
        case .outline: Strings.Settings.subtitleEdgeOutline
        case .dropShadow: Strings.Settings.subtitleEdgeDropShadow
        case .outlineAndShadow: Strings.Settings.subtitleEdgeOutlineShadow
        }
    }
}

extension SubtitleStyle.Background {
    var label: String {
        switch self {
        case .none: Strings.Settings.subtitleBackgroundNone
        case .translucent: Strings.Settings.subtitleBackgroundTranslucent
        case .opaque: Strings.Settings.subtitleBackgroundOpaque
        }
    }
}
