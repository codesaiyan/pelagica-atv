//
//  SubtitleOverlay.swift
//  Pelagica
//

import AetherEngine
import SwiftUI

/// Draws the cues AetherEngine publishes. The engine does not paint subtitles, so the host does.
struct SubtitleOverlay: View {
    let controller: PlayerEngineController
    let style: SubtitleStyle

    @State private var size: CGSize = .zero

    var body: some View {
        ZStack {
            ForEach(controller.subtitleCues) { cue in
                switch cue.body {
                case let .text(text):
                    textCue(text)
                        .frame(width: size.width * 0.9)
                        .position(x: size.width / 2, y: size.height * 0.9)
                case let .richText(runs):
                    textCue(runs.map(\.text).joined())
                        .frame(width: size.width * 0.9)
                        .position(x: size.width / 2, y: size.height * 0.9)
                case let .image(image):
                    imageCue(image, in: size)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .allowsHitTesting(false)
    }

    private func textCue(_ text: String) -> some View {
        Text(text)
            .font(.custom(style.font.familyName, size: style.pointSize).weight(style.isBold ? .bold : .regular))
            .foregroundStyle(style.color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, LayoutSpacing.regular)
            .padding(.vertical, LayoutSpacing.compact)
            .background(style.backgroundColor, in: RoundedRectangle(cornerRadius: 10))
            .shadow(color: style.shadowColor, radius: style.shadowRadius, x: 0, y: 3)
    }

    private func imageCue(_ image: SubtitleImage, in size: CGSize) -> some View {
        let rect = image.position.isEmpty ? CGRect(x: 0, y: 0.82, width: 1, height: 0.18) : image.position
        let width = size.width * rect.width
        let height = size.height * rect.height
        return Image(decorative: image.cgImage, scale: 1)
            .resizable()
            .interpolation(.high)
            .frame(width: width, height: height)
            .position(x: size.width * rect.midX, y: size.height * rect.midY)
    }
}
