//
//  SettingsPlaybackSection.swift
//  Pelagica
//

import AetherEngine
import SwiftUI

struct SettingsPlaybackSection: View {
    @Environment(AppState.self) private var appState
    @State private var displayHasDolbyVision = false

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
            pickerRow(
                Strings.Settings.dolbyVisionOnHDR10Title,
                subtitle: Strings.Settings.dolbyVisionOnHDR10Subtitle,
                selection: Binding(
                    get: { appState.playbackPreferences.dolbyVisionOnHDR10Mode },
                    set: { appState.playbackPreferences.dolbyVisionOnHDR10Mode = $0 }
                ),
                label: { $0.title }
            )
            .disabled(displayHasDolbyVision)
            .opacity(displayHasDolbyVision ? 0.4 : 1)

            pickerRow(
                Strings.Settings.enhancedUpscalingTitle,
                subtitle: Strings.Settings.enhancedUpscalingSubtitle,
                selection: Binding(
                    get: { appState.playbackPreferences.upscalingMode },
                    set: { appState.playbackPreferences.upscalingMode = $0 }
                ),
                label: { $0.title }
            )

            pickerRow(
                Strings.Settings.animationStyleTitle,
                subtitle: Strings.Settings.animationStyleSubtitle,
                selection: Binding(
                    get: { appState.playbackPreferences.animationStyle },
                    set: { appState.playbackPreferences.animationStyle = $0 }
                ),
                label: { $0.title }
            )
            .disabled(appState.playbackPreferences.upscalingMode != .withAnimation)
            .opacity(appState.playbackPreferences.upscalingMode == .withAnimation ? 1 : 0.4)

            toggleRow(
                Strings.Settings.fullHDUpscalingTitle,
                subtitle: Strings.Settings.fullHDUpscalingSubtitle,
                isOn: Binding(
                    get: { appState.playbackPreferences.fullHDUpscaling },
                    set: { appState.playbackPreferences.fullHDUpscaling = $0 }
                )
            )

            toggleRow(
                Strings.Settings.deinterlaceDecombTitle,
                subtitle: Strings.Settings.deinterlaceDecombSubtitle,
                isOn: Binding(
                    get: { appState.playbackPreferences.deinterlaceDecomb },
                    set: { appState.playbackPreferences.deinterlaceDecomb = $0 }
                )
            )

            toggleRow(
                Strings.Settings.scrubPreview,
                subtitle: Strings.Settings.scrubPreviewSubtitle,
                isOn: Binding(
                    get: { appState.playbackPreferences.showScrubPreview },
                    set: { appState.playbackPreferences.showScrubPreview = $0 }
                )
            )

            if appState.playbackPreferences.showScrubPreview {
                toggleRow(
                    Strings.Settings.serverTrickplay,
                    subtitle: Strings.Settings.serverTrickplaySubtitle,
                    isOn: Binding(
                        get: { appState.playbackPreferences.preferServerTrickplay },
                        set: { appState.playbackPreferences.preferServerTrickplay = $0 }
                    )
                )
            }
        }
        .task {
            displayHasDolbyVision = AetherEngine.displayCapabilities.supportsDolbyVision
        }
    }

    private func toggleRow(_ title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                Text(title)
                Text(subtitle)
                    .font(.calloutText)
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(PelagicaToggleStyle())
        .padding(.horizontal, -LayoutSpacing.roomy)
    }

    private func pickerRow<Value: Hashable & CaseIterable>(
        _ title: String,
        subtitle: String,
        selection: Binding<Value>,
        label: @escaping (Value) -> String
    ) -> some View where Value.AllCases: RandomAccessCollection {
        HStack(alignment: .center, spacing: LayoutSpacing.regular) {
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                Text(title)
                    .foregroundStyle(.white)
                    .font(.heading)
                Text(subtitle)
                    .font(.calloutText)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: LayoutSpacing.regular)

            PelagicaPicker(
                title: title,
                selection: selection,
                options: Value.allCases.map { PelagicaPickerOption(value: $0, label: label($0)) }
            )
            .frame(maxWidth: 400)
        }
    }
}
