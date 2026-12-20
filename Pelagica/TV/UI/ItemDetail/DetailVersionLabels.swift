//
//  DetailVersionLabels.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

enum DetailVersionLabels {
    /// Row titles use a shared technical label, unless the server
    /// names the versions differently.
    static func labels(for versions: [MediaSourceInfo]) -> [String] {
        let titles = versions.map { version -> String? in
            let trimmed = version.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed?.isEmpty == false ? trimmed : nil
        }
        let usesTitles = Set(titles.compactMap { $0 }).count >= 2
        var labels = zip(versions, titles).map { version, title in
            usesTitles ? (title ?? version.detailTechnicalLabel) : version.detailTechnicalLabel
        }
        let counts = Dictionary(labels.map { ($0, 1) }, uniquingKeysWith: +)
        labels = zip(labels, versions).map { label, version in
            guard counts[label, default: 0] > 1 else { return label }
            let suffix = version.detailVersionDetailLabel
            return suffix.isEmpty ? label : "\(label) · \(suffix)"
        }
        return labels
    }

    static func label(for version: MediaSourceInfo, among versions: [MediaSourceInfo]) -> String {
        guard let index = versions.firstIndex(where: { $0.id == version.id }) else {
            return version.detailTechnicalLabel
        }
        let labels = labels(for: versions)
        guard labels.indices.contains(index) else { return version.detailTechnicalLabel }
        return labels[index]
    }
}
