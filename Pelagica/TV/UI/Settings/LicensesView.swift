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
                VStack(alignment: .leading, spacing: 40) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Strings.Settings.openSourceLicensesTitle)
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(.white)

                        Text(Strings.Settings.pelagicaLicenseNotice("GPL-3.0", "github.com/PelagicaApp/pelagica-atv"))
                            .font(.system(size: 22))
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 16) {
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
                .padding(60)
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
            
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(license.name)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)
                    
                    Text("\(license.license) ⋅ \(license.url)")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                }
                
                LicenseTextView(text: license.text)
            }
            .padding(60)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct LicenseTextView: UIViewRepresentable {
    let text: String
    
    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.backgroundColor = .clear
        textView.textColor = UIColor.white.withAlphaComponent(0.85)
        textView.font = .monospacedSystemFont(ofSize: 20, weight: .regular)
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.isUserInteractionEnabled = true
        textView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
        textView.showsVerticalScrollIndicator = true
        return textView
    }
    
    func updateUIView(_ textView: UITextView, context: Context) {
        if textView.text != text {
            textView.text = text
        }
    }
}

#Preview {
    NavigationStack {
        LicensesView()
    }
}
