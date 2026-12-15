//
//  FocusableCard.swift
//  Pelagica
//

import SwiftUI

/// How a card draws focus.
enum CardFocusMode {
    /// The platform's own tvOS focus effect, as Apple's apps use.
    case system
    /// Pelagica's own halo, for surfaces that need it.
    case halo
}

/// A card that reports focus and a press. The default uses the system focus
/// effect: tvOS lifts, lights and scales the card itself.
struct FocusableCard<Content: View>: View {
    var focusMode: CardFocusMode = .system
    var onFocusChange: ((Bool) -> Void)? = nil
    /// A new value asks the card to take focus, used when the viewer enters a row.
    var focusRequest: Int = 0
    let action: () -> Void
    @ViewBuilder let content: (_ isFocused: Bool) -> Content

    @FocusState private var isFocused: Bool
    /// A press longer than this is a hold, not a click, and does nothing.
    @State private var holdReachedLimit = false

    var body: some View {
        switch focusMode {
        case .system:
            Button(action: action) {
                content(isFocused)
            }
            .buttonStyle(.card)
            .focused($isFocused)
            .onChange(of: isFocused) { _, focused in
                onFocusChange?(focused)
            }
            .onChange(of: focusRequest) { _, _ in
                isFocused = true
            }
            .accessibilityAddTraits(.isButton)

        case .halo:
            content(isFocused)
                .contentShape(Rectangle())
                .focusable()
                .focused($isFocused)
                .focusEffectDisabled()
                .onChange(of: isFocused) { _, focused in
                    onFocusChange?(focused)
                }
                .onChange(of: focusRequest) { _, _ in
                    isFocused = true
                }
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
    }

    private static var holdLimit: TimeInterval { 0.4 }
}
