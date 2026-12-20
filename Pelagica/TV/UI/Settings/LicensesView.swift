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

private struct LicenseRow: View {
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

private struct LicenseDetailView: View {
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

private struct LicenseTextView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.code)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    NavigationStack {
        LicensesView()
    }
}
