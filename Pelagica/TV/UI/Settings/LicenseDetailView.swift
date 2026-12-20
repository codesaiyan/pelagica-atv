//
//  LicenseDetailView.swift
//  Pelagica
//

import SwiftUI

struct LicenseDetailView: View {
    let license: OpenSourceLicense

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                VStack(alignment: .leading, spacing: LayoutSpacing.snug) {
                    Text(license.name)
                        .font(.screenTitle)
                        .foregroundStyle(.white)

                    Text("\(license.license) ⋅ \(license.url)")
                        .font(.calloutText)
                        .foregroundStyle(.secondary)
                }

                LicenseTextView(text: license.text)
            }
            .padding(LayoutSpacing.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
