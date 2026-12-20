//
//  DetailTrack.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

struct DetailTrack: Identifiable, Hashable {
    let id: Int
    let displayTitle: String
    let secondaryTitle: String?
    let isDefault: Bool

    init?(stream: MediaStream) {
        guard let index = stream.index else { return nil }
        id = index
        let trimmedTitle = stream.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle?.isEmpty == false ? trimmedTitle : nil
        let display = stream.displayTitle ?? title ?? stream.language ?? stream.codec ?? ""
        displayTitle = display.isEmpty ? "Track \(index)" : display
        if let title, display.range(of: title, options: .caseInsensitive) == nil {
            secondaryTitle = title
        } else {
            secondaryTitle = nil
        }
        isDefault = stream.isDefault ?? false
    }
}
