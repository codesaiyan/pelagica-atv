//
//  PelagicaApp.swift
//  Pelagica
//

import SwiftUI

@main
struct PelagicaApp: App {
    init() {
        // Images dominate the traffic. A bigger in-memory cache stops the same poster being
        // downloaded again as rows scroll. The disk cache stays off, so the app writes no image files.
        URLCache.shared = URLCache(memoryCapacity: 128 * 1024 * 1024, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
