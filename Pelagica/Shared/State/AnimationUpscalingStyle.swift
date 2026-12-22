//
//  AnimationUpscalingStyle.swift
//  Pelagica
//

import AetherEngine
import Foundation

/// The look of the line-art scaler, three fixed presets over the engine's Anime4K modes.
/// Sharp is mode A (restore, then upscale), Soft mode B (a gentler restore), Natural the bare
/// upscale, which keeps film grain and painted texture. The network size is always small on tvOS.
nonisolated enum AnimationUpscalingStyle: String, CaseIterable, Sendable, Identifiable {
    case sharp
    case soft
    case natural

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sharp: Strings.Settings.animationStyleSharp
        case .soft: Strings.Settings.animationStyleSoft
        case .natural: Strings.Settings.animationStyleNatural
        }
    }

    var lineArtMode: LineArtSettings.Mode {
        switch self {
        case .sharp: .restore
        case .soft: .restoreSoft
        case .natural: .upscaleOnly
        }
    }
}
