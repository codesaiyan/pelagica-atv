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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PlayerTransportChipLabel(face: face, alwaysShowsLabel: alwaysShowsLabel)
        }
        .buttonStyle(PlainActionButtonStyle())
        .focusEffectDisabled()
    }
}

private struct PlayerTransportChipLabel: View {
    let face: PlayerChipFace
    let alwaysShowsLabel: Bool

    @Environment(\.isFocused) private var isFocused
    @State private var labelWidth: CGFloat = 0

    private var showsLabel: Bool { alwaysShowsLabel || isFocused }

    private var foreground: Color {
        if isFocused { return .black }
        return face.isNoted ? .white : .white.opacity(0.6)
    }

    var body: some View {
        HStack(spacing: LayoutSpacing.none) {
            Image(systemName: face.icon)
                .font(.playerChipLabel)
            Text(face.label)
                .font(.playerChipLabel)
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
                        } action: { width in
                            labelWidth = width
                        }
                }
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, showsLabel ? LayoutSpacing.regular : LayoutSpacing.medium)
        .padding(.vertical, LayoutSpacing.snug)
        .fixedSize(horizontal: true, vertical: false)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(.white)
                .opacity(isFocused ? 1 : 0)
        }
        .animation(.smooth(duration: 0.32), value: isFocused)
    }
}
