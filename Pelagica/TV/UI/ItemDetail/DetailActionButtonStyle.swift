//
//  DetailActionButtonStyle.swift
//  Pelagica
//

import SwiftUI

extension View {
    /// Compact action button beside Play; the system bordered style keeps the native tvOS focus lift.
    func detailActionButtonStyle() -> some View {
        buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
    }
}
