//
//  ServerConnectModel.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Observation

@MainActor
@Observable
final class ServerConnectModel {
    var address = ""
    private(set) var isConnecting = false
    private(set) var errorMessage: String?
    private(set) var discoveredServers: [JellyfinClient.PublicServer] = []

    var canConnect: Bool {
        !address.trimmingCharacters(in: .whitespaces).isEmpty && !isConnecting
    }

    /// Collects servers announcing themselves on the local network until the task is cancelled.
    func discoverServers() async {
        do {
            for try await server in JellyfinClient.discover() where !discoveredServers.contains(server) {
                discoveredServers.append(server)
            }
        } catch {
        }
    }

    /// Resolves the typed address, returning nil and setting `errorMessage` when no server answers.
    func connect(appState: AppState) async -> DiscoveredServer? {
        guard canConnect else { return nil }
        errorMessage = nil
        isConnecting = true
        defer { isConnecting = false }
        do {
            return try await appState.resolveServer(fromInput: address)
        } catch {
            errorMessage = Strings.Login.couldNotFindServer
            return nil
        }
    }
}
