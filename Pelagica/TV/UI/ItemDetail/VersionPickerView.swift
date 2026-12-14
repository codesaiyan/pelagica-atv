//
//  VersionPickerView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Lists the versions of one title with their full specs, and returns the picked one.
struct VersionPickerView: View {
    let versions: [MediaSourceInfo]
    let selectedID: String?
    let onSelect: (MediaSourceInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Text(Strings.Item.versions)
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)

            ScrollView {
                VStack(spacing: 16) {
                    ForEach(versions, id: \.id) { source in
                        row(source)
                    }
                }
            }
        }
        .padding(80)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(PelagicaBackground())
        .onAppear {
            focusedID = versions.first { $0.id == selectedID }?.id ?? versions.first?.id
        }
        .onExitCommand { dismiss() }
    }

    private func row(_ source: MediaSourceInfo) -> some View {
        let id = source.id ?? ""
        let isFocused = focusedID == id
        let isSelected = source.id == selectedID

        return Button {
            onSelect(source)
            dismiss()
        } label: {
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(source.versionLabel)
                        .font(.system(size: 30, weight: .semibold))
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)

                    if let details = source.versionDetails {
                        Text(details)
                            .font(.system(size: 22))
                            .foregroundStyle(isFocused ? Color.black.opacity(0.7) : Color.white.opacity(0.6))
                    }
                }

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 26, weight: .semibold))
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isFocused ? Color.white : Color.white.opacity(0.08))
            )
            .foregroundStyle(isFocused ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
        .focused($focusedID, equals: id)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
