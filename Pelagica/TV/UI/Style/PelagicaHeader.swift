//
//  PelagicaHeader.swift
//  Pelagica
//

import SwiftUI

struct PelagicaHeader: View {
    var body: some View {
        VStack(spacing: LayoutSpacing.regular) {
            PelagicaIcon(size: 64)
            Text("Pelagica")
                .font(.screenTitle)
                .foregroundStyle(.white)
        }
    }
}
