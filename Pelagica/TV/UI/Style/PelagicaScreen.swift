//
//  PelagicaScreen.swift
//  Pelagica
//

import SwiftUI

struct PelagicaScreen<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(spacing: LayoutSpacing.xLarge) {
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, LayoutSpacing.topBarInset)
        }
    }
}
