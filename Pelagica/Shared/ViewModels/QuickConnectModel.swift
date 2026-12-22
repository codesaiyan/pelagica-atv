//
//  QuickConnectModel.swift
//  Pelagica
//

import Foundation
import Observation

@MainActor
@Observable
final class QuickConnectModel {
    let server: DiscoveredServer

    private(set) var code: String?
    private(set) var errorMessage: String?

    private var pollingTask: Task<Void, Never>?
    private let clock: any Clock<Duration>

    init(server: DiscoveredServer, clock: any Clock<Duration> = ContinuousClock()) {
        self.server = server
        self.clock = clock
    }

    /// Requests a code, then polls until the user approves it, which signs in through `appState`.
    func start(appState: AppState) async {
        do {
            let result = try await appState.initiateQuickConnect(server: server)
            guard let result else {
                errorMessage = Strings.Login.quickConnectFailed
                return
            }
            code = result.code
            startPolling(secret: result.secret, appState: appState)
        } catch {
            errorMessage = Strings.Login.quickConnectFailed
        }
    }

    func stop() {
        pollingTask?.cancel()
    }

    /// Link to the server's web Quick Connect page with the code filled in, for a QR code.
    var quickConnectURL: URL? {
        guard let code, !code.isEmpty else { return nil }

        guard var components = URLComponents(url: server.url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        components.path = "/web/"
        components.fragment = "/quickconnect?code=\(code)"

        return components.url
    }

    private func startPolling(secret: String, appState: AppState) {
        pollingTask?.cancel()
        let server = server
        let clock = clock
        pollingTask = Task {
            while !Task.isCancelled {
                try? await clock.sleep(for: .seconds(2))
                if Task.isCancelled { return }

                do {
                    let isAuthenticated = try await appState.checkQuickConnectStatus(server: server, secret: secret)
                    if isAuthenticated {
                        try await appState.authenticateQuickConnect(server: server, secret: secret)
                        return
                    }
                } catch {
                    errorMessage = Strings.Login.quickConnectFailed
                    return
                }
            }
        }
    }
}
