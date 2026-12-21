//
//  DetailBadgeValue.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated struct DetailBadgeValue {
    let text: String
    let icon: DetailBadgeIcon?

    init(text: String, icon: DetailBadgeIcon? = nil) {
        self.text = text
        self.icon = icon
    }
}
