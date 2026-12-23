//
//  DetailVersionPickerView.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import SwiftUI

/// Full-screen list of the available versions, focused on the one in force.
struct DetailVersionPickerView: View {
    let versions: [MediaSourceInfo]
    let selectedID: String?
    let onSelect: (MediaSourceInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedID: String?

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                Text(DetailStrings.versions)
                    .font(.screenTitle)
                    .foregroundStyle(.white)
                    .padding(.horizontal, LayoutSpacing.roomy)

                ScrollView {
                    VStack(spacing: LayoutSpacing.snug) {
                        ForEach(versions.enumerated(), id: \.element.id) { _, version in
                            Button {
                                guard version.detailIsAvailable else { return }
                                onSelect(version)
                                dismiss()
                            } label: {
                                row(for: version)
                            }
                            .buttonStyle(VersionRowStyle())
                            .focused($focusedID, equals: version.id)
                            .disabled(!version.detailIsAvailable)
                        }
                    }
                    .padding(LayoutSpacing.roomy)
                }
                .scrollIndicators(.hidden)
            }
            .frame(maxWidth: 1100)
            .padding(.vertical, LayoutSpacing.screenEdge)
            .focusSection()
        }
        .onAppear {
            focusedID = initialFocusID
        }
        .onExitCommand { dismiss() }
    }

    private var initialFocusID: String? {
        guard let selectedID else { return versions.first?.id }
        return versions.first { $0.id?.caseInsensitiveCompare(selectedID) == .orderedSame }?.id
            ?? versions.first?.id
    }

    private func row(for version: MediaSourceInfo) -> some View {
        HStack(spacing: LayoutSpacing.menuRowGap) {
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                Text(verbatim: version.versionLabel)
                    .font(.bodyText)
                    .multilineTextAlignment(.leading)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                if let details = version.versionDetails {
                    Text(verbatim: details)
                        .font(.cardMetadata)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.leading)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if isSelected(version) {
                Image(systemName: "checkmark")
                    .font(.heading)
            }
        }
        .accessibilityAddTraits(isSelected(version) ? .isSelected : [])
    }

    private func isSelected(_ version: MediaSourceInfo) -> Bool {
        guard let selectedID else { return false }
        return version.id?.caseInsensitiveCompare(selectedID) == .orderedSame
    }
}

private struct VersionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        VersionRowBody(configuration: configuration)
    }

    private struct VersionRowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        private let cornerRadius: CGFloat = 16

        var body: some View {
            configuration.label
                .foregroundStyle(.white)
                .padding(.horizontal, LayoutSpacing.section)
                .padding(.vertical, LayoutSpacing.roomy)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Color.white.opacity(isFocused ? 0.08 : 0))
                )
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.99 : (isFocused ? 1.02 : 1))
                .opacity(isEnabled ? 1 : 0.4)
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}
