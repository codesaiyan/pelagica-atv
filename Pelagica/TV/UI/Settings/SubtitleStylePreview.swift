//
//  SubtitleStylePreview.swift
//  Pelagica
//

import SwiftUI

/// An approximation of how the player will draw the styles
struct SubtitleStylePreview: View {
    let style: SubtitleStyle

    private let frameHeight: CGFloat = 240

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [Color(red: 0.18, green: 0.32, blue: 0.42), Color(red: 0.55, green: 0.48, blue: 0.36)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Text(Strings.Settings.subtitlePreviewText)
                .font(.custom(style.font.familyName, size: style.pointSize * 0.33))
                .bold(style.isBold)
                .foregroundStyle(Color(rgb: style.textColor.rgb))
                .modifier(SubtitleEdge(edge: style.edge))
                .padding(.horizontal, LayoutSpacing.compact)
                .background(backgroundColor)
                .padding(.bottom, LayoutSpacing.regular)
        }
        .frame(maxWidth: .infinity)
        .frame(height: frameHeight)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .animation(.easeOut(duration: 0.15), value: style)
    }

    private var backgroundColor: Color {
        switch style.background {
        case .none: .clear
        case .translucent: .black.opacity(0.6)
        case .opaque: .black
        }
    }
}
