//
//  ScrubPreviewViewHost.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import SwiftUI
import UIKit

/// Wraps the engine's compositor preview view for sources whose colour only the system compositor
/// applies (Dolby Vision Profile 5 and AV1 Profile 10.0). The engine exposes no SwiftUI wrapper.
struct ScrubPreviewViewHost: UIViewRepresentable {
    let view: AetherScrubPreviewView

    func makeUIView(context: Context) -> AetherScrubPreviewView {
        view.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: AetherScrubPreviewView, context: Context) {}
}
