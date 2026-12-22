//
//  NextEpisodePillView.swift
//  Pelagica
//

import SwiftUI

/// Floating next-episode prompt shown in the bottom-right while the transport is hidden.
/// The metadata line sits above the pill, centered while it fits and sliding left past it.
struct NextEpisodePillView: View {
    let prompt: NextEpisodePrompt
    let countdownProgress: Double?
    let availableWidth: CGFloat
    let action: () -> Void

    @State private var pillWidth: CGFloat = 0
    @State private var lineWidth: CGFloat = 0

    private var width: CGFloat {
        min(PlayerPillLayout.stackWidth, max(0, availableWidth))
    }

    private var lineOffset: CGFloat {
        let budget = pillWidth + PlayerPillLayout.metadataOverhang * 2
        guard pillWidth > 0, lineWidth > budget else { return 0 }
        return -(min(lineWidth, availableWidth) - budget) / 2
    }

    private var lineFrameWidth: CGFloat? {
        lineWidth > 0 ? min(lineWidth, availableWidth) : nil
    }

    var body: some View {
        Button(action: action) {
            NextEpisodePillFace(label: prompt.label, countdownProgress: countdownProgress)
        }
        .buttonStyle(PlainActionButtonStyle())
        .focusEffectDisabled()
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measuredWidth in
            if pillWidth != measuredWidth { pillWidth = measuredWidth }
        }
        .overlay(alignment: .top) {
            if let metadata = prompt.metadata {
                metadataLine(metadata)
            }
        }
        .frame(width: width, height: PlayerPillLayout.stackHeight, alignment: .bottomTrailing)
    }

    private func metadataLine(_ metadata: String) -> some View {
        Text(metadata)
            .font(.playerPillMetadata)
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.tail)
            .shadow(
                color: .black.opacity(0.75),
                radius: PlayerPillLayout.metadataShadowRadius,
                y: PlayerPillLayout.metadataShadowY
            )
            .frame(width: lineFrameWidth)
            .background {
                Text(metadata)
                    .font(.playerPillMetadata)
                    .lineLimit(1)
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { measuredWidth in
                        if lineWidth != measuredWidth { lineWidth = measuredWidth }
                    }
            }
            .offset(
                x: lineOffset,
                y: -(PlayerPillLayout.metadataLineHeight + PlayerPillLayout.stackSpacing)
            )
    }
}

private struct NextEpisodePillFace: View {
    let label: String
    let countdownProgress: Double?

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(spacing: PlayerPillLayout.iconSpacing) {
            CountdownRingIcon(progress: countdownProgress, diameter: PlayerPillLayout.ringDiameter)
            Text(label)
                .font(.playerPillLabel)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .playerGlassPill()
        .overlay(
            Capsule()
                .strokeBorder(.white, lineWidth: PlayerPillLayout.focusStrokeWidth)
                .opacity(isFocused ? 1 : 0)
        )
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}
