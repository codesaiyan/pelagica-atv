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

extension Color {
    init(rgb: Int) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
