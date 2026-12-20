//
//  MediaArtworkStyle.swift
//  Pelagica
//

import SwiftUI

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
