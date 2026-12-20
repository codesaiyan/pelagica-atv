//
//  LicensesView.swift
//  Pelagica
//

import SwiftUI

struct LicensesView: View {
    @State private var licenses: [OpenSourceLicense] = []

    var body: some View {
        ZStack {
            PelagicaBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: LayoutSpacing.xLarge) {
                    VStack(alignment: .leading, spacing: LayoutSpacing.medium) {
                        Text(Strings.Settings.openSourceLicensesTitle)
                            .font(.screenTitle)
                            .foregroundStyle(.white)

                        Text(Strings.Settings.pelagicaLicenseNotice("GPL-3.0", "github.com/PelagicaApp/pelagica-atv"))
                            .font(.calloutText)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: LayoutSpacing.regular) {
                        ForEach(licenses) { license in
                            NavigationLink {
                                LicenseDetailView(license: license)
                            } label: {
                                LicenseRow(license: license)
                            }
                            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
                        }
                    }
                }
                .padding(LayoutSpacing.page)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .task {
            licenses = await OpenSourceLicense.load()
        }
    }
}

#Preview {
    NavigationStack {
        LicensesView()
    }
}
