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

    var body: some View {
        if controller.subtitleCues.isEmpty && controller.secondarySubtitleCues.isEmpty {
            EmptyView()
        } else {
            GeometryReader { proxy in
                let size = proxy.size
                ZStack {
                    ForEach(controller.subtitleCues) { cue in
                        if case let .image(image) = cue.body {
                            imageCue(image, in: size)
                        }
                    }
                    VStack(spacing: LayoutSpacing.compact) {
                        ForEach(controller.secondarySubtitleCues) { cue in
                            if let text = cueText(for: cue) { textCue(text) }
                        }
                        ForEach(controller.subtitleCues) { cue in
                            if let text = cueText(for: cue) { textCue(text) }
                        }
                    }
                    .frame(width: size.width * 0.9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, size.height * 0.1)
                }
                .frame(width: size.width, height: size.height)
            }
            .allowsHitTesting(false)
        }
    }

    private func cueText(for cue: SubtitleCue) -> String? {
        switch cue.body {
        case let .text(text):
            return text
        case let .richText(runs):
            return runs.map(\.text).joined()
        case .image:
            return nil
        }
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
