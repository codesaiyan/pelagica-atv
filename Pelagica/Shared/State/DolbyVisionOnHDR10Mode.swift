//
//  DolbyVisionOnHDR10Mode.swift
//  Pelagica
//

import Foundation

/// "Dolby Vision on HDR10 Displays": off, on for every Profile 8.1 / 7 file, or on except for a
/// file that also carries HDR10+, which keeps its HDR10+.
nonisolated enum DolbyVisionOnHDR10Mode: String, CaseIterable, Sendable, Identifiable {
    case off
    case enabled
    case hdr10PlusFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: Strings.Settings.dolbyVisionOnHDR10Off
        case .enabled: Strings.Settings.dolbyVisionOnHDR10On
        case .hdr10PlusFirst: Strings.Settings.dolbyVisionOnHDR10PlusFirst
        }
    }

    init(force: Bool, preferHDR10Plus: Bool) {
        self = !force ? .off : (preferHDR10Plus ? .hdr10PlusFirst : .enabled)
    }
}
