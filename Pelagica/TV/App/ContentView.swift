//
//  ContentView.swift
//  Pelagica
//

import SwiftUI

struct ContentView: View {
    @State private var appState = AppState()

    var body: some View {
        Group {
            if appState.isRestoringSession {
                PageLoadingView(text: Strings.Common.loading)
            } else if appState.isLoggedIn {
                MainView()
            } else if appState.showsProfilePicker {
                ProfileSelectView()
            } else {
                AuthFlowView(initialServer: appState.reauthServer)
            }
        }
        .remoteMessageOverlay()
        .environment(appState)
        .environment(appState.remoteControl)
        .preferredColorScheme(.dark)
        .task { await appState.restoreSession() }
        .onOpenURL { url in
            appState.pendingDeepLink = DeepLink(url: url)
        }
    }
}

#Preview {
    ContentView()
}
