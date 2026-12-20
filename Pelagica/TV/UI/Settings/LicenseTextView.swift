//
//  LicenseTextView.swift
//  Pelagica
//

import SwiftUI

struct LicenseTextView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.code)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
