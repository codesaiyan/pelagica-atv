//
//  ServerConnectView.swift
//  Pelagica
//

import SwiftUI
import JellyfinAPI

struct ServerConnectView: View {
    @Environment(AppState.self) private var appState
    @Binding var path: NavigationPath

    @State private var model = ServerConnectModel()

    var body: some View {
        @Bindable var model = model
        PelagicaScreen {
            PelagicaHeader()

            VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
                Text(Strings.Login.enterManually)
                    .foregroundStyle(.secondary)

                PelagicaField(
                    placeholder: "jellyfin.example.com",
                    text: $model.address,
                    label: Strings.Login.serverAddress,
                    contentType: .URL,
                    onCommit: connectManually
                )

                Button {
                    connectManually()
                } label: {
                    Text(model.isConnecting ? Strings.Login.connecting : Strings.Login.connect)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .primary))
                .disabled(!model.canConnect)

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.callout)
                }

                if !appState.profiles.isEmpty {
                    Button {
                        appState.cancelAddingProfile()
                    } label: {
                        Text(Strings.Profiles.backToProfiles)
                    }
                    .buttonStyle(PelagicaButtonStyle(emphasis: .plain))
                }
            }
            .frame(maxWidth: 700)

            if !model.discoveredServers.isEmpty {
                VStack(alignment: .leading, spacing: LayoutSpacing.regular) {
                    Text(Strings.Login.discoveredServers)
                        .foregroundStyle(.secondary)

                    VStack(spacing: LayoutSpacing.medium) {
                        ForEach(model.discoveredServers) { server in
                            Button {
                                path.append(AuthRoute.loginMethod(DiscoveredServer(name: server.name, url: server.url)))
                            } label: {
                                HStack {
                                    Image(systemName: "server.rack")
                                    Text(server.name).bold()
                                    Spacer()
                                    Text(server.url.absoluteString)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(PelagicaButtonStyle(emphasis: .secondary))
                        }
                    }
                }
                .frame(maxWidth: 700)
            }
        }
        .task { await model.discoverServers() }
    }

    private func connectManually() {
        guard model.canConnect else { return }
        Task {
            if let server = await model.connect(appState: appState) {
                path.append(AuthRoute.loginMethod(server))
            }
        }
    }
}

#Preview {
    ServerConnectView(path: .constant(NavigationPath()))
        .environment(AppState())
}
