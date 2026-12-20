//
//  PelagicaField.swift
//  Pelagica
//

import SwiftUI

struct PelagicaField: View {
    var placeholder: String
    @Binding var text: String
    var isSecure = false
    var label = ""
    var contentType: UITextContentType?
    var onCommit: () -> Void = {}

    @FocusState private var isFocused: Bool
    private let cornerRadius: CGFloat = 16

    var body: some View {
        ZStack(alignment: .leading) {
            Color.white.opacity(0.08)

            PelagicaFieldVisibleText(placeholder: placeholder, text: text, isSecure: isSecure)

            PelagicaFieldInput(
                text: $text,
                label: label,
                isSecure: isSecure,
                contentType: contentType,
                onCommit: onCommit,
                isFocused: $isFocused
            )
        }
        .frame(height: 76)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1.5)
        )
        .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
    }
}
