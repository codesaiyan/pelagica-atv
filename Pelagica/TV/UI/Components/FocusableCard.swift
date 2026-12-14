//
//  FocusableCard.swift
//  Pelagica
//

import SwiftUI

/// A card that takes focus without being a button.
///
/// tvOS draws a wide white halo around a focused button, and no modifier removes it, so a card
/// that wants a ring of its own must not be a `NavigationLink` or a `Button`. This takes focus on
/// its own and reports the press, the way Sodalite's `FocusableCard` does.
struct FocusableCard<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: (_ isFocused: Bool) -> Content

    @FocusState private var isFocused: Bool
    /// A press longer than this is a hold, not a click, and does nothing.
    @State private var holdReachedLimit = false

    var body: some View {
        content(isFocused)
            .contentShape(Rectangle())
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onLongPressGesture(minimumDuration: Self.holdLimit) {
                holdReachedLimit = true
            } onPressingChanged: { pressing in
                if pressing {
                    holdReachedLimit = false
                } else if !holdReachedLimit {
                    action()
                }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private static var holdLimit: TimeInterval { 0.4 }
}
