//
//  DetailVersionMenuItems.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailVersionMenuItems: View {
    let model: ItemDetailModel

    var body: some View {
        Button {
            Task { await model.selectVersion(id: nil) }
        } label: {
            Label(DetailStrings.automatic, systemImage: model.hasVersionPreference ? "circle" : "checkmark")
            if let automatic = model.automaticVersion {
                Text(DetailVersionLabels.label(for: automatic, among: model.versions))
            }
        }

        Divider()

        let labels = model.versionLabels
        ForEach(model.versions.enumerated(), id: \.element.id) { index, version in
            Button {
                guard let id = version.id else { return }
                Task { await model.selectVersion(id: id) }
            } label: {
                Label(labels[index], systemImage: isChecked(version) ? "checkmark" : "circle")
                if version.detailIsAvailable {
                    Text(version.detailVersionDetailLabel)
                } else {
                    Text(DetailStrings.fileUnavailable)
                }
            }
            .disabled(!version.detailIsAvailable)
        }
    }

    private func isChecked(_ version: MediaSourceInfo) -> Bool {
        guard model.hasVersionPreference else { return false }
        guard let selectedID = model.selectedVersionID else { return false }
        return version.id?.caseInsensitiveCompare(selectedID) == .orderedSame
    }
}
