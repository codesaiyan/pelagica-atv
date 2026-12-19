//
//  TabBarBackPressHandler.swift
//  Pelagica
//
//  Handles Menu pressed while the native sidebar has focus, so a pushed page
//  still goes back one step instead of letting the app quit. From Strimr.
//

import SwiftUI
import UIKit

struct TabBarBackPressHandler: UIViewRepresentable {
    let canGoBack: () -> Bool
    let goBack: () -> Void

    func makeUIView(context: Context) -> HandlerView {
        HandlerView()
    }

    func updateUIView(_ view: HandlerView, context: Context) {
        view.canGoBack = canGoBack
        view.goBack = goBack
    }

    final class HandlerView: UIView, UIGestureRecognizerDelegate {
        var canGoBack: () -> Bool = { false }
        var goBack: () -> Void = {}

        private lazy var recognizer: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(handlePress))
            recognizer.allowedPressTypes = [NSNumber(value: UIPress.PressType.menu.rawValue)]
            recognizer.delegate = self
            return recognizer
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldReceive _: UIPress) -> Bool {
            isFocusOutsidePage && window?.rootViewController?.presentedViewController == nil && canGoBack()
        }

        @objc private func handlePress() {
            guard canGoBack() else { return }
            goBack()
        }

        private var isFocusOutsidePage: Bool {
            guard let focusedItem = window?.windowScene?.focusSystem?.focusedItem else { return true }
            guard let focusedView = focusedItem as? UIView else { return false }
            return sequence(first: focusedView, next: \.superview).contains { $0 is UITabBar }
        }
    }
}
