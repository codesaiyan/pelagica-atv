//
//  PelagicaPicker.swift
//  Pelagica
//

import SwiftUI

struct PelagicaPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [PelagicaPickerOption<Value>]

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: LayoutSpacing.regular) {
                if let leading = selectedOption?.leading {
                    Text(leading)
                }
                Text(selectedOption?.label ?? "")
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.iconMedium)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
        .fullScreenCover(isPresented: $isPresented) {
            PelagicaPickerList(title: title, selection: $selection, options: options)
        }
    }

    private var selectedOption: PelagicaPickerOption<Value>? {
        options.first { $0.value == selection }
    }
}
