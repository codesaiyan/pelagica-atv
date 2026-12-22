//
//  EnhancedUpscalingMode.swift
//  Pelagica
//

import Foundation

/// The Enhanced Upscaling picker. `withAnimation` keeps the automatic scaler for everything else
/// and gives animated titles the engine's line-art scaler.
nonisolated enum EnhancedUpscalingMode: String, CaseIterable, Sendable, Identifiable {
    case off
    case enabled
    case withAnimation

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: Strings.Settings.enhancedUpscalingOff
        case .enabled: Strings.Settings.enhancedUpscalingOn
        case .withAnimation: Strings.Settings.enhancedUpscalingWithAnimation
        }
    }

    init(enhanced: Bool, lineArt: Bool) {
        self = !enhanced ? .off : (lineArt ? .withAnimation : .enabled)
    }
}
