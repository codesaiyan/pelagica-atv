//
//  DirectPlayItems.swift
//  Pelagica
//

import JellyfinAPI

extension BaseItemDto {
    var playsDirectly: Bool {
        type == .musicVideo || type == .video
    }
}

extension CollectionType {
    var playsDirectly: Bool {
        self == .musicvideos
    }
}
