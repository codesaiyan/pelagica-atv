//
//  AttributionsView.swift
//  Pelagica
//

import SwiftUI

struct AttributionsView: View {
    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.xLarge) {
                Text(Strings.Settings.attributionsTitle)
                    .font(.screenTitle)
                    .foregroundStyle(.white)

                HStack(spacing: LayoutSpacing.section) {
                    Image("tmdb")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 60)

                    Text(Strings.Settings.tmdbAttribution)
                        .foregroundStyle(.secondary)
                        .font(.bodyRegular)

                    Spacer()
                }
                .padding(.horizontal, LayoutSpacing.section)
                .padding(.vertical, LayoutSpacing.section)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))

                NavigationLink {
                    LicensesView()
                } label: {
                    Text(Strings.Settings.openSourceLicensesTitle)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
                .frame(maxWidth: 480)
            }
            .padding(LayoutSpacing.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#Preview {
    AttributionsView()
}
