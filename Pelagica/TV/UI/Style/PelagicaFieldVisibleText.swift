//
//  PelagicaFieldVisibleText.swift
//  Pelagica
//

import SwiftUI

struct PelagicaFieldVisibleText: View {
    let placeholder: String
    let text: String
    let isSecure: Bool

    var body: some View {
        Group {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundStyle(Color.white.opacity(0.35))
            } else {
                Text(isSecure ? String(repeating: "•", count: text.count) : text)
                    .foregroundStyle(Color.white)
            }
        }
        .font(.inputText)
        .lineLimit(1)
        .padding(.horizontal, LayoutSpacing.section)
    }
}
