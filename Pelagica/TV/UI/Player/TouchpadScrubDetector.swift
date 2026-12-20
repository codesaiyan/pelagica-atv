//
//  TouchpadScrubDetector.swift
//  Pelagica
//

import SwiftUI
import UIKit

struct TouchpadScrubDetector: UIViewRepresentable {
    enum Event {
        case began
        case scrub(TimeInterval)
        case ended
    }

    var isEnabled: Bool
    let onEvent: (Event) -> Void

    func makeUIView(context: Context) -> TouchpadPanView {
        let view = TouchpadPanView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: TouchpadPanView, context: Context) {
        view.onEvent = onEvent
        view.isEnabled = isEnabled
    }

    static func dismantleUIView(_ view: TouchpadPanView, coordinator: ()) {
        view.detach()
    }
}
