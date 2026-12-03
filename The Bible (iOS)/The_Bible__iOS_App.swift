//
//  The_Bible__iOS_App.swift
//  The Bible (iOS)
//
//  Created by William Creecy on 11/7/25.
//

import SwiftUI
import SwiftData
import UIKit
import UserNotifications
import CloudKit
import OSLog

final class BibleAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let pendingVerseOfDayNotificationKey = "pendingVerseOfDayNotification"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in await PrayerReminderScheduler.registerCategories() }
        // Before any screen reads saved verse text, remove markup saved by older versions.
        StoredVerseTextCleaner.cleanSavedTextIfNeeded()
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        let destination = request.content.userInfo["destination"] as? String
        let isVerseOfDay = destination == "verseOfDay"
            || request.identifier.hasPrefix("verse-of-day-refresh-")

        if isVerseOfDay {
            UserDefaults.standard.set(true, forKey: Self.pendingVerseOfDayNotificationKey)
            Task { @MainActor in
                AppRouter.shared.open(.verseOfDayNotification)
            }
        } else if destination == StreakReminderScheduler.destination {
            // Streak reminders open Home, where the Reading Streak card lives.
            Task { @MainActor in
                AppRouter.shared.open(.tab(.home))
            }
        } else if destination == PrayerReminderScheduler.destination {
            let reminderID = (request.content.userInfo[PrayerReminderScheduler.reminderIDKey] as? String)
                .flatMap(UUID.init(uuidString:))
            let action = response.actionIdentifier
            Task { @MainActor in
                guard let reminderID else {
                    AppRouter.shared.open(.prayerList)
                    return
                }
                switch action {
                case PrayerReminderScheduler.snoozeAction:
                    await PrayerReminderScheduler.snooze(reminderID: reminderID)
                case PrayerReminderScheduler.startGuidedAction:
                    AppRouter.shared.open(.prayerReminder(id: reminderID, kind: .guided))
                case PrayerReminderScheduler.startTimerAction:
                    AppRouter.shared.open(.prayerReminder(id: reminderID, kind: .prayer))
                case UNNotificationDismissActionIdentifier:
                    break
                default:
                    // Tapping the reminder starts what it's set to, straight away.
                    AppRouter.shared.open(.prayerReminder(id: reminderID, kind: nil))
                }
            }
        } else if destination == PrayerReminderScheduler.legacyDestination {
            // An earlier version's reminder, delivered before this one replaced it.
            Task { @MainActor in
                AppRouter.shared.open(.prayerList)
            }
        } else if destination == ReadingPlanReminderScheduler.destination {
            let planID = request.content.userInfo["planID"] as? String
            Task { @MainActor in
                AppRouter.shared.open(.readingPlan(planID))
            }
        }

        completionHandler()
    }
}

@main
struct The_Bible__iOS_App: App {
    @UIApplicationDelegateAdaptor(BibleAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    private static let persistenceLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "The Bible",
        category: "PersistenceStore"
    )

    private let sharedModelContainer: ModelContainer
    /// Shown in Settings so a fallback store is never mistaken for working sync.
    private let persistenceStoreMode: PersistenceStoreMode
    #if DEBUG
    /// Set from Settings > Developer Tools to preview the store fallback banner.
    @AppStorage(AppStorageKey.debugForcedStoreMode) private var debugForcedStoreMode = ""
    #endif

    /// The launch store, or a fallback being simulated in debug builds.
    private var displayedStoreMode: PersistenceStoreMode {
        #if DEBUG
        switch debugForcedStoreMode {
        case "localOnly": return .localOnly
        case "inMemory": return .inMemory
        default: break
        }
        #endif
        return persistenceStoreMode
    }

    init() {
        AppSettingsDefaults.register()
        UITestSupport.configureIfNeeded()
        // Re-bucket old GMT daily keys before any screen reads stats or iCloud sync starts
        // (sync starts in ContentView's onAppear). It runs once and is local only.
        BibleStatsStore.shared.migrateDailyKeysFromGMTToLocalIfNeeded()
        // Start decoding the bundled corpus while SwiftData initializes. Later callers share
        // this load, so the Bible tab and search have the text sooner on a cold launch.
        Task.detached(priority: .userInitiated) {
            _ = await BibleRepository.shared.loadAllBooks()
        }
        let store = AppPerformance.measure("AppLaunchInitialization") {
            Self.makeModelContainer()
        }
        sharedModelContainer = store.container
        persistenceStoreMode = store.mode
    }

    // MARK: - SwiftData (CloudKit-backed with local fallback) + diagnostics
    private static func makeModelContainer() -> (container: ModelContainer, mode: PersistenceStoreMode) {
        let containerID = "iCloud.creecy.bible"

        func debugLog(_ message: @autoclosure () -> String) {
            #if DEBUG
            print(message())
            #endif
        }

        #if DEBUG
        let bundleID = Bundle.main.bundleIdentifier ?? "<unknown bundle id>"
        let teamID = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String ?? "<unknown team id>"
        let buildCfg = ProcessInfo.processInfo.environment["CONFIGURATION"] ?? "<unknown config>"
        debugLog("🔎 SwiftData+CloudKit diagnostics:")
        debugLog("   • Bundle ID: \(bundleID)")
        debugLog("   • Team/AppIdentifierPrefix: \(teamID)")
        debugLog("   • Build configuration: \(buildCfg)")
        debugLog("   • Target container: \(containerID)")
        #endif

        func logError(_ prefix: String, error: Error) {
            let nsError = error as NSError
            Self.persistenceLogger.error("\(prefix, privacy: .public); domain=\(nsError.domain, privacy: .public), code=\(nsError.code, privacy: .public).")
            debugLog("❌ \(prefix): \(nsError.domain) (\(nsError.code)) \(nsError.localizedDescription)")
            if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
                debugLog("   ↳ underlying: \(underlying.domain) (\(underlying.code)) \(underlying.localizedDescription)")
                if let serverMessage = underlying.userInfo["ServerErrorDescription"] as? String {
                    debugLog("   ↳ server message: \(serverMessage)")
                }
            }
        }

        #if DEBUG
        // Extra diagnostics: probe common locations for stale/default stores.
        func logLikelyStoreLocations() {
            // App documents and application support
            let fm = FileManager.default
            let urls: [URL?] = [
                fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                fm.urls(for: .documentDirectory, in: .userDomainMask).first
            ]
            for u in urls.compactMap({ $0 }) {
                debugLog("   • App path: \(u.path)")
                let defaultStore = u.appendingPathComponent("default.store")
                if fm.fileExists(atPath: defaultStore.path) {
                    debugLog("     ↳ Found app default.store at: \(defaultStore.path)")
                }
                let wal = u.appendingPathComponent("default.store-wal")
                let shm = u.appendingPathComponent("default.store-shm")
                if fm.fileExists(atPath: wal.path) { debugLog("     ↳ Found app default.store-wal at: \(wal.path)") }
                if fm.fileExists(atPath: shm.path) { debugLog("     ↳ Found app default.store-shm at: \(shm.path)") }
            }

            // App Group container (used elsewhere in the app for widgets, etc.)
            if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.bible.app") {
                let support = groupURL.appendingPathComponent("Library").appendingPathComponent("Application Support")
                debugLog("   • App Group path: \(support.path)")
                let defaultStore = support.appendingPathComponent("default.store")
                if fm.fileExists(atPath: defaultStore.path) {
                    debugLog("     ↳ Found group default.store at: \(defaultStore.path)")
                }
                let wal = support.appendingPathComponent("default.store-wal")
                let shm = support.appendingPathComponent("default.store-shm")
                if fm.fileExists(atPath: wal.path) { debugLog("     ↳ Found group default.store-wal at: \(wal.path)") }
                if fm.fileExists(atPath: shm.path) { debugLog("     ↳ Found group default.store-shm at: \(shm.path)") }
            } else {
                debugLog("   • App Group path: <nil> (group.bible.app not available for this run/build?)")
            }
        }

        debugLog("🔎 Probing likely store locations (before ModelContainer init)…")
        logLikelyStoreLocations()
        #endif

        // UI tests get an empty in-memory library that never syncs, so a test run can't
        // read or change the person's notes, highlights, or prayer lists.
        if UITestSupport.isActive {
            do {
                let testConfig = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
                let container = try ModelContainer(
                    for: ReadingProgress.self,
                        Favorite.self,
                        Bookmark.self,
                        SavedCrossReference.self,
                        VerseNote.self,
                        UserNote.self,
                        PrayerList.self,
                        PrayerTopic.self,
                    configurations: testConfig
                )
                return (container, .inMemory)
            } catch {
                fatalError("Could not create the UI test ModelContainer: \(error)")
            }
        }

        // Primary: CloudKit-backed configuration
        do {
            debugLog("➡️ Creating CloudKit-backed ModelContainer…")
            let cloudKitConfig = ModelConfiguration(
                // Use your iCloud container identifier
                cloudKitDatabase: .private(containerID)
            )
            let container = try ModelContainer(
                for: ReadingProgress.self,
                    Favorite.self,
                    Bookmark.self,
                    SavedCrossReference.self,
                    VerseNote.self,
                    UserNote.self,
                    PrayerList.self,
                    PrayerTopic.self,
                configurations: cloudKitConfig
            )
            #if DEBUG
            Self.persistenceLogger.notice("Initialized the CloudKit-backed SwiftData store.")
            debugLog("✅ CloudKit-backed ModelContainer initialized successfully.")
            debugLog("🔎 CloudKit ModelContainer ready. (Local cache path is managed by the system.)")
            #endif

            return (container, .cloudKit)
        } catch {
            logError("Failed to create CloudKit-backed ModelContainer", error: error)
            debugLog("⚠️ Falling back to local on-disk SwiftData store.")
        }

        // Fallback: default local store (on-disk)
        do {
            debugLog("➡️ Creating local on-disk ModelContainer (default location)…")
            let localContainer = try ModelContainer(
                for: ReadingProgress.self,
                    Favorite.self,
                    Bookmark.self,
                    SavedCrossReference.self,
                    VerseNote.self,
                    UserNote.self,
                    PrayerList.self,
                    PrayerTopic.self
            )
            Self.persistenceLogger.notice("Using the local-only SwiftData fallback; iCloud sync is unavailable.")

            #if DEBUG
            debugLog("ℹ️ Using local on-disk SwiftData store (no CloudKit). Data will NOT sync between devices.")
            debugLog("🔎 Probing likely store locations (after local container init)…")
            logLikelyStoreLocations()
            #endif

            return (localContainer, .localOnly)
        } catch {
            logError("Failed to create local on-disk ModelContainer", error: error)
            debugLog("⚠️ Attempting in-memory fallback.")
        }

        // Final fallback: in-memory so the app can still run
        do {
            debugLog("➡️ Creating in-memory ModelContainer…")
            let memoryConfig = ModelConfiguration(isStoredInMemoryOnly: true)
            let container = try ModelContainer(
                for: ReadingProgress.self,
                    Favorite.self,
                    Bookmark.self,
                    SavedCrossReference.self,
                    VerseNote.self,
                    UserNote.self,
                    PrayerList.self,
                    PrayerTopic.self,
                configurations: memoryConfig
            )
            Self.persistenceLogger.fault("Using the in-memory SwiftData fallback; changes will not persist.")
            debugLog("ℹ️ Using in-memory SwiftData store. Data will NOT persist or sync.")
            return (container, .inMemory)
        } catch {
            fatalError("Could not create any ModelContainer (including in-memory): \(error)")
        }
    }

    // MARK: - CloudKit
    @State private var cloudKitManager = CloudKitManager(containerIdentifier: "iCloud.creecy.bible")

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(cloudKitManager)
                .environment(\.persistenceStoreMode, displayedStoreMode)
                .task {
                    AppPerformance.measure("AppStartupMaintenance") {
                        // Drafts used to live in UserDefaults; move them to files and drop stale ones.
                        NoteDraftStore.migrateLegacyDrafts()
                        NoteDraftStore.pruneOldDrafts()
                    }

                    await AppPerformance.measure("CloudKitPrepare") {
                        await cloudKitManager.prepare()
                    }
                    // iCloud key-value sync is started by ContentView.

                    // Removed StoreKit environment hint to avoid Simulator auth logs when not using StoreKit.
                }
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        UNUserNotificationCenter.current().setBadgeCount(0, withCompletionHandler: nil)
                        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                        Task { await cloudKitManager.refresh() }
                        Task { await StreakReminderScheduler.refresh() }
                        Task { await ReadingPlanReminderScheduler.refresh() }
                        Task { await PrayerReminderScheduler.refresh() }
                        ReadingPlanWidgetMirror.update(from: .shared)
                    case .background:
                        // iCloudSyncCoordinator pushes its own keys when the app enters the background.
                        // Drops today's reminder if reading in this session met the goal.
                        Task { await StreakReminderScheduler.refresh() }
                        Task { await ReadingPlanReminderScheduler.refresh() }
                        // Skips today's prayer reminders once today's prayer is recorded.
                        Task { await PrayerReminderScheduler.refresh() }
                    default:
                        break
                    }
                }
                .onAppear {
                    CloudKitManager.logEntitlementHints(containerIdentifier: "iCloud.creecy.bible")
                }
                // Handle widget deep links here too, and broadcast a tab switch.
                .onOpenURL { url in
                    if BibleReferenceLinker.parse(url: url) != nil {
                        AppRouter.shared.open(.scripturePreview(url))
                        return
                    }
                    guard url.scheme?.lowercased() == "thebible" else { return }
                    let host = url.host?.lowercased() ?? ""
                    if host == "home" {
                        AppRouter.shared.open(.tab(.home))
                        return
                    }
                    // Let ContentView handle other deep links (like thebible://open?...).
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
