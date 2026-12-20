//
//  CardFocusObserver.swift
//  Pelagica
//

import SwiftUI

/// Reads `cardFocusCount` apart from the home body, so focus moves along a row do not redraw the home.
struct CardFocusObserver: View {
    @Environment(HomeFocusModel.self) private var focusModel
    let onCardFocus: () -> Void

    var body: some View {
        Color.clear
            .onChange(of: focusModel.cardFocusCount) {
                onCardFocus()
            }
    }
}
