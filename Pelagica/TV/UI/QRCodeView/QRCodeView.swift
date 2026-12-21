//
//  QRCodeView.swift
//  Pelagica
//

import CoreGraphics
import SwiftUI

struct QRCodeView: View {
    let content: String
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1.0)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.white
            }
        }
        .task(id: content) {
            image = QRCodeGenerator.generate(from: content)
        }
    }
}
