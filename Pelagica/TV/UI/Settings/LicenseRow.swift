//
//  LicenseRow.swift
//  Pelagica
//

import SwiftUI

struct LicenseRow: View {
    let license: OpenSourceLicense

    var body: some View {
        HStack {
            Text(license.name)

            if let version = license.version {
                Text(version)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(license.license)
                .foregroundStyle(.secondary)
        }
    }
}
