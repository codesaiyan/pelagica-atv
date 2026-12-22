//
//  PlayerTransportChipView.swift
//  Pelagica
//

import SwiftUI

/// A transport chip in the Sodalite skin. An unfocused chip shows its glyph only.
/// When focused it fills with the player accent and reveals its label.
struct PlayerTransportChipView: View {
    let face: PlayerChipFace
    var alwaysShowsLabel = false
    var countdownProgress: Double?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PlayerTransportChipLabel(
                face: face,
                alwaysShowsLabel: alwaysShowsLabel,
                countdownProgress: countdownProgress
            )
        }
        .buttonStyle(PlainActionButtonStyle())
        .focusEffectDisabled()
    }
}

private struct PlayerTransportChipLabel: View {
    let face: PlayerChipFace
    let alwaysShowsLabel: Bool
    let countdownProgress: Double?

    @Environment(\.isFocused) private var isFocused
    @State private var labelWidth: CGFloat = 0

    /// Matches the callout line height the chip glyphs use.
    private static let countdownRingDiameter: CGFloat = 37

    private var showsLabel: Bool { alwaysShowsLabel || isFocused }

    private var foreground: Color {
        if isFocused { return .black }
        return face.isNoted ? .white : .white.opacity(0.6)
    }

    var body: some View {
        HStack(spacing: LayoutSpacing.none) {
            if let countdownProgress {
                CountdownRingIcon(
                    progress: countdownProgress,
                    diameter: Self.countdownRingDiameter,
                    color: isFocused ? .black : .white
                )
            } else {
                Image(systemName: face.icon)
                    .font(.playerChipLabel)
                    .modifier(SnappedChipForeground(style: foreground, isFocused: isFocused))
            }
            Text(face.label)
                .font(.playerChipLabel)
                .modifier(SnappedChipForeground(style: foreground, isFocused: isFocused))
                .lineLimit(1)
                .padding(.leading, LayoutSpacing.snug)
                .fixedSize()
                .frame(width: showsLabel ? labelWidth : LayoutSpacing.none, alignment: .leading)
                .opacity(showsLabel ? 1 : 0)
                .clipped()
                .background {
                    Text(face.label)
                        .font(.playerChipLabel)
                        .lineLimit(1)
                        .padding(.leading, LayoutSpacing.snug)
                        .fixedSize()
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { newWidth in
                            if labelWidth != newWidth { labelWidth = newWidth }
                        }
                }
        }
        .padding(.horizontal, showsLabel ? LayoutSpacing.regular : LayoutSpacing.medium)
        .padding(.vertical, LayoutSpacing.snug)
        .fixedSize(horizontal: true, vertical: false)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(.white)
                .animation(nil) { $0.opacity(isFocused ? 1 : 0) }
        }
        .scaleEffect(isFocused ? 1.08 : 1)
        .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 10, y: 5)
        .animation(.smooth(duration: 0.32), value: isFocused)
    }
}

private struct SnappedChipForeground: ViewModifier {
    let style: Color
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(style)
            .transaction(value: isFocused) { transaction in
                transaction.animation = nil
            }
    }
}
