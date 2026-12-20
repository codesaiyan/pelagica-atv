//
//  SubtitleStyleSettings.swift
//  Pelagica
//

import SwiftUI

struct SubtitleStyleSettings: View {
    @Environment(SubtitleStyleStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
            SubtitleStylePreview(style: store.style)

            row(Strings.Settings.size) {
                picker(\.textSize, title: Strings.Settings.size) { $0.label }
            }
            row(Strings.Settings.subtitleFont) {
                picker(\.font, title: Strings.Settings.subtitleFont) { $0.label }
            }
            row(Strings.Settings.subtitleColor) {
                picker(\.textColor, title: Strings.Settings.subtitleColor) { $0.label }
            }
            row(Strings.Settings.subtitleEdge) {
                picker(\.edge, title: Strings.Settings.subtitleEdge) { $0.label }
            }
            row(Strings.Settings.subtitleBackground) {
                picker(\.background, title: Strings.Settings.subtitleBackground) { $0.label }
            }

            Toggle(isOn: binding(\.isBold)) {
                Text(Strings.Settings.subtitleBold)
            }
            .toggleStyle(PelagicaToggleStyle())
            .padding(.horizontal, -LayoutSpacing.roomy)

            HStack(spacing: LayoutSpacing.regular) {
                Text(Strings.Settings.subtitleStyleDescription)
                    .font(.calloutText)
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    store.reset()
                } label: {
                    Text(Strings.Settings.subtitleStyleReset)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
                .frame(maxWidth: 250)
                .disabled(store.style == .default)
            }
        }
    }

    private func row<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: LayoutSpacing.regular) {
            Text(label)
                .foregroundStyle(.white)
                .font(.heading)

            Spacer()

            control()
                .frame(maxWidth: 400)
        }
    }

    private func picker<Value: Hashable & CaseIterable>(
        _ keyPath: WritableKeyPath<SubtitleStyle, Value>,
        title: String,
        label: @escaping (Value) -> String
    ) -> some View where Value.AllCases: RandomAccessCollection {
        PelagicaPicker(
            title: title,
            selection: binding(keyPath),
            options: Value.allCases.map { PelagicaPickerOption(value: $0, label: label($0)) }
        )
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<SubtitleStyle, Value>) -> Binding<Value> {
        Binding(
            get: { store.style[keyPath: keyPath] },
            set: { newValue in store.update { $0[keyPath: keyPath] = newValue } }
        )
    }
}

/// An approximation of how the player will draw the styles
private struct SubtitleStylePreview: View {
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

private struct SubtitleEdge: ViewModifier {
    let edge: SubtitleStyle.Edge

    func body(content: Content) -> some View {
        switch edge {
        case .none:
            content
        case .outline:
            content
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .shadow(color: .black, radius: 0, x: -1, y: -1)
                .shadow(color: .black, radius: 0, x: 1, y: -1)
                .shadow(color: .black, radius: 0, x: -1, y: 1)
        case .dropShadow:
            content.shadow(color: .black.opacity(0.85), radius: 1, x: 0, y: 2)
        case .outlineAndShadow:
            content
                .shadow(color: .black.opacity(0.8), radius: 0.5, x: 0, y: 0)
                .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1.5)
        }
    }
}

private extension Color {
    init(rgb: Int) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
