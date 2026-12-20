//
//  PageLoadingView.swift
//  Pelagica
//

import SwiftUI

struct PageLoadingView: View {
    var text: String

    var body: some View {
        ZStack {
            PelagicaBackground()
            VStack(spacing: LayoutSpacing.large) {
                ProgressView()
                Text(text)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    PageLoadingView(text: "Restoring session...")
}
