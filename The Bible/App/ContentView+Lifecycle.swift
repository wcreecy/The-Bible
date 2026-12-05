import SwiftData
import SwiftUI
import UserNotifications

// Launch work, scene-phase and tab changes, and the game and mindful-minutes time tracking
// they drive.
extension ContentView {
    func handleAppear() {
        // The only place iCloud key-value sync starts; stats pull and merge on launch.
        iCloudSyncCoordinator.shared.start()
        clearAppIconBadge()
        ReadingSessionsStore.shared.prewarm()

        // One-time cleanup of deprecated keys
        UserDefaults.standard.removeObject(forKey: AppStorageKey.fontFamilyPreference)

        if !didCleanupAppTimeKeys {
            UserDefaults.standard.removeObject(forKey: AppStorageKey.appTotalActiveSeconds)
            UserDefaults.standard.removeObject(forKey: AppStorageKey.appActiveStart)
            didCleanupAppTimeKeys = true
        }
        if !didCleanupKeepScreenOnKey {
            UserDefaults.standard.removeObject(forKey: AppStorageKey.keepScreenOn)
            didCleanupKeepScreenOnKey = true
        }

        bibleStore.ensureLoaded()
        // Seeds the single reading position from the records it replaced (runs once).
        ReadingPositionStore.shared.migrateIfNeeded(modelContext: modelContext)
        // Brings a bookmark that arrived through iCloud to the Continue Reading widget.
        Bookmark.mirrorToWidget(in: modelContext)
        openBibleReaderAtLaunchIfNeeded()
        scheduleInitialDataMaintenance()

        Task.detached {
            _ = await BibleReferenceLinker.linkify("")
        }

        Task { @MainActor in
            await Task.yield()
            if selectedTab == .home {
                PrayerTimerActivityController.shared.ensureSavedFocusIfNeeded()
            }
        }

        UserDefaults.standard.removeObject(forKey: AppStorageKey.lastBackgroundedAt)
        updateGameTimeTracking()
        updateMindfulMinutesTracking()

        // Initialize previousTab at launch
        previousTab = selectedTab
        handlePendingVerseOfDayNotification()

        // A request made before this view existed (for example a notification tapped
        // at launch) is still waiting in the router.
        if let pending = router.latest {
            handle(pending)
        }
    }

    /// SwiftData cleanup can fetch every saved record. It is important for data quality,
    /// but should not compete with the first screen's content on launch.
    private func scheduleInitialDataMaintenance() {
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            _ = await BibleRepository.shared.loadAllBooks()
            guard !Task.isCancelled else { return }
            AppPerformance.measure("InitialDataMaintenance") {
                SwiftDataDeduplicator.run(in: modelContext)
            }
            await SavedConnectionTakeawayMigration.run(in: modelContext)
            PrayerTopic.archivePastEvents(in: modelContext)
        }
    }

    func handleSelectedTabChange(from oldValue: AppTab, to newValue: AppTab) {
        updateGameTimeTracking()
        updateMindfulMinutesTracking()

        // Leaving Games ends any active round and returns its navigation stack to the game list.
        if oldValue == .games && newValue != .games {
            returnToGameSelection()

            // Notify listeners that game stats context changed so Home card can animate if visible
            AppDataChanges.shared.gameStatsChanged()
        }

        if newValue == .home {
            Task { @MainActor in
                await Task.yield()
                PrayerTimerActivityController.shared.ensureSavedFocusIfNeeded()
            }
        }
        // Update previousTab for next transition detection
        previousTab = newValue
    }

    func handleScenePhaseChange(_ newValue: ScenePhase) {
        switch newValue {
        case .active:
            // A Verse of the Day badge represents a notification received while away.
            clearAppIconBadge()
            // Returning to the app counts as activity, so time counts before the first touch.
            UserActivityMonitor.shared.recordInteraction()
            // Pull and merge stats changed on other devices while the app was away.
            iCloudSyncCoordinator.shared.refreshAfterReturningToForeground()
            // Topics set to archive after their date move to Archived once it has passed.
            PrayerTopic.archivePastEvents(in: modelContext)
            // Duplicates only arrive with CloudKit imports, which post
            // NSPersistentStoreRemoteChange; that runs the deduplicator off this path.
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        case .inactive:
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        case .background:
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
            ReadingPositionStore.shared.flush()
            // An open game stays open: switching apps or taking a call pauses it, and the
            // player comes back to the same round.
        @unknown default:
            break
        }
    }

    private func returnToGameSelection() {
        guard !gamesPath.isEmpty else { return }
        gamesPath = NavigationPath()
    }

    private var isPlayingGame: Bool {
        scenePhase == .active && selectedTab == .games && !gamesPath.isEmpty && wordChallenge == nil
    }

    private var isOnBibleTab: Bool {
        scenePhase == .active && selectedTab == .bible
    }

    /// Writing study notes and highlights counts as study time.
    private var isOnNotesTab: Bool {
        scenePhase == .active && selectedTab == .more && morePath.last == .notes
    }

    /// Keeps Health mindful-session tracking in sync with foreground Bible and game activity.
    func updateMindfulMinutesTracking() {
        StudyTimeTracker.shared.setApplicationActive(scenePhase == .active)

        if isOnBibleTab {
            MindfulMinutesTracker.shared.start(.bibleTab)
        } else {
            MindfulMinutesTracker.shared.stop(.bibleTab)
        }

        if isOnNotesTab {
            MindfulMinutesTracker.shared.start(.notesTab)
        } else {
            MindfulMinutesTracker.shared.stop(.notesTab)
        }

        if isPlayingGame {
            MindfulMinutesTracker.shared.start(.game)
        } else {
            MindfulMinutesTracker.shared.stop(.game)
        }
    }

    /// Call after any change to the scene phase, selected tab, or Games navigation.
    func updateGameTimeTracking() {
        gameTime.update(isPlaying: isPlayingGame)
    }

    /// A Verse of the Day badge only indicates that the app has not been opened since it arrived.
    private func clearAppIconBadge() {
        Task {
            try? await UNUserNotificationCenter.current().setBadgeCount(0)
        }
    }
}
