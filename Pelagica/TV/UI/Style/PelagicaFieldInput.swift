//
//  PelagicaFieldInput.swift
//  Pelagica
//

import SwiftUI

struct PelagicaFieldInput: View {
    @Binding var text: String
    let label: String
    let isSecure: Bool
    let contentType: UITextContentType?
    let onCommit: () -> Void
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        Group {
            if isSecure {
                SecureField(label, text: $text, onCommit: onCommit)
                    .focused(isFocused)
                    .textContentType(contentType)
            } else {
                TextField(label, text: $text, onCommit: onCommit)
                    .focused(isFocused)
                    .autocorrectionDisabled()
                    .textContentType(contentType)
            }
        }
        .foregroundStyle(.clear)
        .tint(.clear)
        .compositingGroup()
        .opacity(0.02) // It needs to be at least 0.02 to be focusable
        .padding(.horizontal, LayoutSpacing.section)
    }
}
