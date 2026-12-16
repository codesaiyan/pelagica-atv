//
//  PelagicaApp.swift
//  Pelagica
//

import SwiftUI

@main
struct PelagicaApp: App {
    init() {
        ArtworkImage.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
