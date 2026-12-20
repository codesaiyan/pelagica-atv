//
//  PelagicaPickerList.swift
//  Pelagica
//

import SwiftUI

struct PelagicaPickerList<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [PelagicaPickerOption<Value>]

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedValue: Value?

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                Text(title)
                    .font(.screenTitle)
                    .foregroundStyle(.white)
                    .padding(.horizontal, LayoutSpacing.roomy)

                ScrollView {
                    VStack(spacing: LayoutSpacing.snug) {
                        ForEach(options) { option in
                            Button {
                                selection = option.value
                                dismiss()
                            } label: {
                                row(for: option)
                            }
                            .buttonStyle(PelagicaPickerRowStyle())
                            .focused($focusedValue, equals: option.value)
                        }
                    }
                    .padding(LayoutSpacing.roomy)
                }
            }
            .frame(width: 860)
            .padding(.vertical, LayoutSpacing.screenEdge)
            .focusSection()
        }
        .defaultFocus($focusedValue, selection)
        .onExitCommand { dismiss() }
    }

    private func row(for option: PelagicaPickerOption<Value>) -> some View {
        HStack(spacing: LayoutSpacing.roomy) {
            if let leading = option.leading {
                Text(leading)
            }
            Text(option.label)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .opacity(option.value == selection ? 1 : 0)
        }
    }
}
