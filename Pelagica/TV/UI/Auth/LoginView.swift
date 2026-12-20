//
//  LoginView.swift
//  Pelagica
//

import SwiftUI

struct LoginView: View {
    @Environment(AppState.self) private var appState
    let server: DiscoveredServer
    @Binding var path: NavigationPath

    @State private var username = ""
    @State private var password = ""
    @State private var isLoggingIn = false
    @State private var errorMessage: String?

    var body: some View {
        PelagicaScreen {
            PelagicaHeader()

            VStack(alignment: .leading, spacing: LayoutSpacing.roomy) {
                PelagicaField(
                    placeholder: Strings.Login.username,
                    text: $username,
                    label: Strings.Login.username,
                    contentType: .username
                )
                PelagicaField(
                    placeholder: Strings.Login.password,
                    text: $password,
                    isSecure: true,
                    label: Strings.Login.password,
                    contentType: .password,
                    onCommit: signIn
                )

                Button {
                    signIn()
                } label: {
                    Text(isLoggingIn ? Strings.Login.loggingIn : Strings.Login.login)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .primary))
                .disabled(username.isEmpty || isLoggingIn)

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.callout)
                }

                Button {
                    path.removeLast()
                } label: {
                    Text(Strings.Common.back)
                }
                .buttonStyle(PelagicaButtonStyle(emphasis: .plain))
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: 700)
        }
    }

    private func signIn() {
        guard !username.isEmpty, !isLoggingIn else { return }
        errorMessage = nil
        isLoggingIn = true
        Task {
            defer { isLoggingIn = false }
            do {
                try await appState.signIn(server: server, username: username, password: password)
            } catch {
                errorMessage = Strings.Login.invalidCredentials
            }
        }
    }
}

#Preview {
    LoginView(
        server: DiscoveredServer(name: "JanNAS", url: URL(string: "http://192.168.178.131:8096")!),
        path: .constant(NavigationPath())
    )
    .environment(AppState())
}
