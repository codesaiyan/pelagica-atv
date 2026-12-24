//
//  MirrorCoordinator+Lifecycle.swift
//  Pelagica
//
//  Start, stop, delete and cache clear share one serial lifecycle queue.
//

import Foundation
import JellyfinAPI

@MainActor
extension MirrorCoordinator {
    /// A reconnect may have missed watch or favorite changes while offline. Refresh only the
    /// real-time rows; leave library rows to the next launch.
    func handleReconnect() {
        guard !isPaused else { return }
        launchEventTask { [weak self] in
            guard let self, self.database != nil else { return }
            await self.forceCatchUp(includeLibraries: false)
            self.refresh()
        }
    }

    func forceCatchUp(includeLibraries: Bool) async {
        guard let database else { return }
        var keys = ["last_progress_sync", "last_favorites_sync", "last_user_state_sync"]
        if includeLibraries {
            keys.append(contentsOf: ["last_views_sync", "last_reconcile_sync"])
        }
        for key in keys {
            await database.clearMeta(key)
        }
    }

    // MARK: - Timers

    /// Folder changes can add or remove a library. Re-read views after the batch settles.
    func scheduleViewsRefresh() {
        guard viewsRefreshTask == nil else { return }
        let clock = self.clock
        viewsRefreshTask = Task { [weak self] in
            try? await clock.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            defer { self.viewsRefreshTask = nil }
            while self.isSyncing {
                try? await clock.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
            }
            guard let database = self.database else { return }
            await database.clearMeta("last_views_sync")
            self.refresh()
        }
    }

    /// Coalesces a burst of commits into one revision, so Home refreshes once per burst.
    func receiveChange(_ kind: MirrorChange.Kind) {
        pendingChangeKind = kind
        changeFlushTask?.cancel()
        let clock = self.clock
        changeFlushTask = Task { [weak self] in
            try? await clock.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self, let kind = self.pendingChangeKind else { return }
            self.pendingChangeKind = nil
            self.changeFlushTask = nil
            self.bump(kind)
        }
    }

    /// Runs the next cold slice later so a large library walk is spread over time.
    func scheduleColdContinuation() {
        guard coldContinuationTask == nil else { return }
        let clock = self.clock
        coldContinuationTask = Task { [weak self] in
            try? await clock.sleep(for: Self.coldSlicePause)
            guard !Task.isCancelled, let self else { return }
            self.coldContinuationTask = nil
            self.refresh()
        }
    }

    // MARK: - Lifecycle

    /// Stops network sync while the app is inactive. The open database stays available.
    func pauseSync() {
        _ = beginPause()
    }

    /// Pauses sync, waits for cancelled work, then waits for in-flight database calls.
    func pauseSyncAndDrain() async {
        let tasks = beginPause()
        for task in tasks {
            await task.value
        }
        await database?.waitUntilIdle()
    }

    private func beginPause() -> [Task<Void, Never>] {
        guard !isPaused else { return pauseDrainTasks }
        isPaused = true
        // An in-progress open must finish, so the database is ready when the app resumes.
        if database != nil { syncTask?.cancel() }
        nextUpTask?.cancel()
        coldContinuationTask?.cancel()
        viewsRefreshTask?.cancel()
        let events = Array(eventTasks.values)
        events.forEach { $0.cancel() }
        pauseDrainTasks = [syncTask, nextUpTask, coldContinuationTask, viewsRefreshTask]
            .compactMap { $0 } + events
        nextUpTask = nil
        coldContinuationTask = nil
        viewsRefreshTask = nil
        return pauseDrainTasks
    }

    func start(profile: Profile, client: JellyfinClient, user: UserDto) {
        isPaused = false
        stop()
        activeProfile = profile
        activeClient = client
        activeUser = user
        let generation = lifecycleGeneration
        // Open after the previous stop finishes closing its tasks and files.
        let previousCleanup = lifecycleTask
        syncTask = Task {
            await openAndSync(
                profile: profile,
                client: client,
                user: user,
                generation: generation,
                previousCleanup: previousCleanup
            )
        }
    }

    /// Cancels the active sync and drops the current database handle.
    func stop() {
        lifecycleGeneration += 1
        let running = [
            syncTask, nextUpTask, changeTask, coldContinuationTask, viewsRefreshTask, changeFlushTask
        ].compactMap { $0 } + Array(eventTasks.values)
        syncTask?.cancel()
        syncTask = nil
        nextUpTask?.cancel()
        nextUpTask = nil
        changeTask?.cancel()
        changeTask = nil
        coldContinuationTask?.cancel()
        coldContinuationTask = nil
        viewsRefreshTask?.cancel()
        viewsRefreshTask = nil
        changeFlushTask?.cancel()
        changeFlushTask = nil
        pendingChangeKind = nil
        progressDirty = false
        eventTasks.removeAll()
        running.forEach { $0.cancel() }
        finishOpening()
        let stopping = database
        database = nil
        setSyncing(false)
        // Cancelled tasks and view-started calls can still hold the database.
        // Wait for all of them before any file removal.
        enqueueLifecycle {
            for task in running {
                await task.value
            }
            await stopping?.waitUntilIdle()
            await stopping?.runMaintenance()
        }
    }

    /// Removes one profile's mirror from disk, stopping it first if it is active.
    func delete(profileID: UUID) {
        if activeProfile?.id == profileID {
            stop()
            activeProfile = nil
            activeClient = nil
            activeUser = nil
        }
        enqueueLifecycle {
            await Task.detached(priority: .utility) {
                MirrorDatabase.removeFiles(profileID: profileID)
            }.value
        }
    }

    /// Clears every mirror and starts a fresh sync for the active profile.
    func clearCache() async {
        let profile = activeProfile
        let client = activeClient
        let user = activeUser
        stop()
        activeProfile = nil
        activeClient = nil
        activeUser = nil
        await enqueueLifecycle {
            await Task.detached(priority: .utility) {
                MirrorDatabase.removeAllFiles()
            }.value
        }.value
        if let profile, let client, let user {
            start(profile: profile, client: client, user: user)
        }
    }

    // MARK: - Lifecycle serialization

    /// Runs one lifecycle step after the previous one, so stop waits, file removal and open
    /// never overlap and old work cannot write into files that are already gone.
    @discardableResult
    private func enqueueLifecycle(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = lifecycleTask
        let task = Task {
            await previous?.value
            await operation()
        }
        lifecycleTask = task
        return task
    }

    /// Tracks a task started from a WebSocket event so stop can cancel and wait for it.
    func launchEventTask(_ operation: @escaping @MainActor () async -> Void) {
        eventSequence += 1
        let id = eventSequence
        eventTasks[id] = Task {
            await operation()
            eventTasks[id] = nil
        }
    }
}
