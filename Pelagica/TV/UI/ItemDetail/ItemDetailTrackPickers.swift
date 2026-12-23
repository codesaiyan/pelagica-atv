//
//  ItemDetailTrackPickers.swift
//  Pelagica
//
//  Version button under the detail actions. It loads tracks on demand, then
//  opens the version list.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailTrackPickers: View {
    let model: ItemDetailModel
    let media: BaseItemDto

    @State private var isShowingVersions = false

    var body: some View {
        if let target = model.trackTarget(for: media), !model.isLoading, offersVersions(for: target) {
            versionsButton(for: target)
                .fullScreenCover(isPresented: $isShowingVersions) {
                    versionPicker()
                }
        }
    }

    private func offersVersions(for target: BaseItemDto) -> Bool {
        if model.tracksLoaded, model.trackItemID == target.id {
            return model.versions.count > 1
        }
        return true
    }

    private func versionsButton(for target: BaseItemDto) -> some View {
        Button {
            Task { await openVersions(for: target) }
        } label: {
            if model.isLoadingTracks {
                ProgressView()
                    .controlSize(.small)
            } else {
                Label(DetailStrings.versions, systemImage: "film.stack")
                    .labelStyle(.iconOnly)
            }
        }
        .buttonStyle(HeroPillButtonStyle())
        .focusEffectDisabled()
        .disabled(model.isLoadingTracks)
        .accessibilityLabel(Text(DetailStrings.versions))
        .accessibilityValue(Text(verbatim: versionSubtitle(for: target) ?? ""))
    }

    private func versionSubtitle(for target: BaseItemDto) -> String? {
        guard model.tracksLoaded, model.trackItemID == target.id else { return nil }
        return model.versionButtonSubtitle
    }

    private func openVersions(for target: BaseItemDto) async {
        if !(model.tracksLoaded && model.trackItemID == target.id) {
            await model.loadTracks(for: target)
        }
        guard model.trackItemID == target.id, model.tracksLoaded, model.versions.count > 1 else {
            return
        }
        isShowingVersions = true
    }

    private func versionPicker() -> some View {
        DetailVersionPickerView(
            versions: model.versions,
            selectedID: model.selectedVersionID
        ) { version in
            guard let id = version.id else { return }
            Task { await model.selectVersion(id: id) }
        }
    }
}
