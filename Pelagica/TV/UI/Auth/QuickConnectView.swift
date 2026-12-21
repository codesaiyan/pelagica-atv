//
//  QuickConnectView.swift
//  Pelagica
//

import LazyState
import SwiftUI

struct QuickConnectView: View {
    @Environment(AppState.self) private var appState
    let server: DiscoveredServer
    @Binding var path: NavigationPath

    @LazyState private var model: QuickConnectModel

    init(server: DiscoveredServer, path: Binding<NavigationPath>) {
        self.server = server
        _path = path
        _model = LazyState { QuickConnectModel(server: server) }
    }

    var body: some View {
        PelagicaScreen {
            PelagicaHeader()

            VStack(spacing: LayoutSpacing.xLarge) {
                VStack(spacing: LayoutSpacing.roomy) {
                    if let errorMessage = model.errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.secondary)
                    }
                    if let code = model.code {
                        if let quickConnectUrl = model.quickConnectURL {
                            QRCodeView(content: quickConnectUrl.absoluteString)
                                .frame(width: 250, height: 250)
                                .padding(LayoutSpacing.close)
                                .background(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        Text(code)
                            .font(.codeLarge)
                            .tracking(20)
                            .foregroundStyle(.white)
                        Text(Strings.Login.quickConnectQrInstructions(server.url.absoluteString))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .font(.bodyRegular)
                    }
                }
                Button {
                    model.stop()
                    path.removeLast()
                } label: {
                    Text(Strings.Common.back)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
            }
            .frame(maxWidth: 700)
        }
        .task {
            await model.start(appState: appState)
        }
        .onDisappear {
            model.stop()
        }
    }
}
