//
//  TrailerPreview.swift
//  Pelagica
//

import AetherEngine
import Combine
import Get
import JellyfinAPI
import SwiftUI

struct TrailerPreview: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase

    let item: BaseItemDto
    let isActive: Bool

    private static let focusDelay: Double = 1.5

    @StateObject private var player = TrailerPreviewPlayer()

    private struct PlaybackKey: Equatable {
        let itemID: String?
        let isActive: Bool
    }

    private var shouldPlay: Bool {
        isActive && scenePhase == .active
    }

    var body: some View {
        Group {
            if let engine = player.engine {
                AetherPlayerSurface(engine: engine)
            }
        }
        .opacity(player.isRendering ? 1 : 0)
        .animation(.easeInOut(duration: 0.5), value: player.isRendering)
        .allowsHitTesting(false)
        .task(id: PlaybackKey(itemID: item.id, isActive: shouldPlay)) {
            guard shouldPlay else {
                player.stop()
                return
            }
            try? await Task.sleep(for: .seconds(Self.focusDelay))
            guard !Task.isCancelled, let url = await trailerURL(), !Task.isCancelled else { return }
            player.play(url: url)
        }
        .onDisappear { player.stop() }
    }

    private func trailerURL() async -> URL? {
        guard let client = appState.client, let itemID = item.id, (item.localTrailerCount ?? 1) > 0 else { return nil }
        let trailers = try? await client.send(Paths.getLocalTrailers(itemID: itemID, userID: appState.currentUser?.id)).value
        guard let trailerID = trailers?.first?.id else { return nil }
        let request = Paths.getVideoStream(itemID: trailerID, parameters: .init(
            isStatic: true,
            mediaSourceID: trailerID
        ))
        return client.url(with: request, queryAPIKey: true)
    }
}

@MainActor
final class TrailerPreviewPlayer: ObservableObject {
    @Published private(set) var isRendering = false

    let engine: AetherEngine?
    private var observers = Set<AnyCancellable>()
    private var url: URL?

    init() {
        let engine = try? AetherEngine()
        self.engine = engine
        // A muted loop behind the home screen should not take the app's audio session.
        engine?.nativeAudioSessionActivationEnabled = false
        engine?.volume = 0
        engine?.$playbackPhase
            .receive(on: DispatchQueue.main)
            .sink { [weak self] phase in
                guard let self else { return }
                switch phase {
                case .playing:
                    self.isRendering = true
                case .ended:
                    self.replay()
                default:
                    break
                }
            }
            .store(in: &observers)
    }

    func play(url: URL) {
        stop()
        self.url = url
        guard let engine else { return }
        Task {
            _ = try? await engine.load(url: url)
            engine.play()
        }
    }

    func stop() {
        isRendering = false
        url = nil
        engine?.stop()
    }

    /// The engine treats `.ended` as terminal, so a looping preview loads again.
    private func replay() {
        guard let url else { return }
        self.url = nil
        play(url: url)
    }
}
