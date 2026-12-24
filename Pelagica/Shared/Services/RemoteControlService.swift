//
//  RemoteControlService.swift
//  Pelagica
//

import Foundation
import JellyfinAPI
import Observation

@MainActor
@Observable
final class RemoteControlService {
    struct Message: Identifiable, Equatable {
        let id = UUID()
        let header: String?
        let text: String?
        let duration: Duration
    }

    var message: Message?

    /// Called when this user's item data changes on the server, from any client.
    var onUserDataChanged: (([UserItemDataDto]) -> Void)?
    /// Called when the server reports library items added, updated or removed.
    var onLibraryChanged: ((LibraryUpdateInfo) -> Void)?
    /// Called after the socket reconnects, so missed events can be reconciled.
    var onReconnect: (() -> Void)?

    private(set) var isConnected = false

    private weak var activePlayback: PlaybackSession?
    private let clock: any Clock<Duration>
    private var socket: JellyfinSocket.Session?
    private var listenTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var userDataTask: Task<Void, Never>?
    private var pendingUserData: [String: UserItemDataDto] = [:]
    private var currentUserID: String?
    private var currentClient: JellyfinClient?
    private var shouldReconnect = false
    private var hasConnected = false
    private var connectionGeneration = 0

    private static let defaultMessageDuration: Duration = .seconds(5)
    private static let userDataDebounce: Duration = .seconds(1)
    private static let reconnectDelay: Duration = .seconds(5)

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    // MARK: - Connection

    func connect(client: JellyfinClient, userID: String? = nil) {
        disconnect()
        currentUserID = userID
        currentClient = client
        shouldReconnect = true
        openSocket(client: client)
    }

    private func openSocket(client: JellyfinClient) {
        connectionGeneration += 1
        let generation = connectionGeneration
        reconnectTask = nil
        let socket = client.socket(
            supportsMediaControl: true,
            supportedCommands: [.displayMessage]
        ).connect()
        self.socket = socket

        listenTask = Task { [weak self] in
            do {
                for try await event in socket.events {
                    guard !Task.isCancelled else { break }
                    switch event {
                    case .connected:
                        self?.connected(generation: generation)
                    case let .message(message):
                        self?.handle(message)
                    default:
                        break
                    }
                }
            } catch {
                print("Pelagica remote control: socket ended: \(error)")
            }
            self?.socketEnded(generation: generation)
        }
    }

    private func connected(generation: Int) {
        guard generation == connectionGeneration else { return }
        isConnected = true
        if hasConnected {
            onReconnect?()
        }
        hasConnected = true
    }

    private func socketEnded(generation: Int) {
        guard generation == connectionGeneration else { return }
        isConnected = false
        socket = nil
        listenTask = nil
        guard shouldReconnect, let client = currentClient else { return }
        scheduleReconnect(generation: generation)
    }

    private func scheduleReconnect(generation: Int) {
        guard reconnectTask == nil else { return }
        let clock = self.clock
        reconnectTask = Task { [weak self] in
            try? await clock.sleep(for: Self.reconnectDelay)
            guard !Task.isCancelled, let self, generation == self.connectionGeneration,
                  self.shouldReconnect, let client = self.currentClient else { return }
            self.reconnectTask = nil
            self.openSocket(client: client)
        }
    }

    func disconnect() {
        shouldReconnect = false
        connectionGeneration += 1
        reconnectTask?.cancel()
        reconnectTask = nil
        listenTask?.cancel()
        listenTask = nil
        userDataTask?.cancel()
        userDataTask = nil
        socket?.disconnect()
        socket = nil
        isConnected = false
        hasConnected = false
        currentClient = nil
        currentUserID = nil
        message = nil
        pendingUserData = [:]
    }

    // MARK: - Active player

    /// True while the player is open, so background refreshes can wait for it to close.
    var isPlaying: Bool { activePlayback != nil }

    func register(_ session: PlaybackSession) {
        activePlayback = session
    }

    func unregister(_ session: PlaybackSession) {
        if activePlayback === session {
            activePlayback = nil
        }
    }

    // MARK: - Commands

    private func handle(_ message: OutboundWebSocketMessage) {
        switch message {
        case let .playstateMessage(message):
            handlePlaystate(message)
        case let .generalCommandMessage(message):
            handleGeneralCommand(message)
        case let .libraryChangedMessage(message):
            handleLibraryChanged(message)
        case let .userDataChangedMessage(message):
            handleUserDataChanged(message)
        default:
            break
        }
    }

    private func handlePlaystate(_ message: PlaystateMessage) {
        switch message.data?.command {
        case .playPause: activePlayback?.controller.togglePlayPause()
        case .stop: activePlayback?.close()
        default: break
        }
    }

    private func handleGeneralCommand(_ message: GeneralCommandMessage) {
        if message.data?.name == .displayMessage {
            showMessage(message.data?.arguments ?? [:])
        }
    }

    private func handleLibraryChanged(_ message: LibraryChangedMessage) {
        if let data = message.data {
            onLibraryChanged?(data)
        }
    }

    private func handleUserDataChanged(_ message: UserDataChangedMessage) {
        guard message.data?.userID == currentUserID else { return }
        receiveUserDataChanges(message.data?.userDataList ?? [])
    }

    func receiveUserDataChanges(_ updates: [UserItemDataDto]) {
        for update in updates {
            let id = update.itemID ?? update.key
            if !id.isEmpty { pendingUserData[id] = update }
        }
        // Bursts arrive during playback, so wait for them to settle.
        userDataTask?.cancel()
        let clock = clock
        userDataTask = Task { [weak self] in
            try? await clock.sleep(for: Self.userDataDebounce)
            guard !Task.isCancelled, let self else { return }
            let updates = Array(self.pendingUserData.values)
            self.pendingUserData.removeAll()
            self.onUserDataChanged?(updates)
        }
    }

    private func showMessage(_ arguments: [String: String]) {
        let header = arguments["Header"].flatMap { $0.isEmpty ? nil : $0 }
        let text = arguments["Text"].flatMap { $0.isEmpty ? nil : $0 }
        guard header != nil || text != nil else { return }
        let duration = arguments["TimeoutMs"].flatMap(Int.init).flatMap { $0 > 0 ? Duration.milliseconds($0) : nil }
        message = Message(header: header, text: text, duration: duration ?? Self.defaultMessageDuration)
    }
}
