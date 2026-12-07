import Foundation
import os
import SwiftData

/// Support for UI tests. When launched with `-UITesting`, the app runs isolated from the
/// person's data:
/// - SwiftData uses an in-memory store with no CloudKit (see `makeModelContainer`).
/// - iCloud key-value sync uses an in-memory stand-in (`CloudKeyValueStore`).
/// - Apple Health is never written to.
/// - Saved settings are backed up before the run and restored on the next normal launch.
/// The settings the tests depend on are also overridden for this launch only, so every run
/// starts from the same Home.
enum UITestSupport {
    nonisolated static let launchArgument = "-UITesting"

    nonisolated static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// Adds sample prayer topics to the test library, for tests of sessions with saved topics.
    nonisolated static let prayerTopicsArgument = "-UITestPrayerTopics"

    /// The topics `-UITestPrayerTopics` adds, in list order.
    static let samplePrayerTopicTitles = ["UI Test Topic", "UI Test Pray Once"]

    /// Fills the in-memory test library with what the launch arguments ask for.
    static func seedTestLibrary(in context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains(prayerTopicsArgument) else { return }
        for (index, title) in samplePrayerTopicTitles.enumerated() {
            let topic = PrayerTopic(title: title)
            topic.archivesWhenPrayed = index == 1
            context.insert(topic)
        }
        context.saveLoggingErrors()
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "The Bible", category: "UITestSupport")

    /// Call before any view reads settings.
    static func configureIfNeeded() {
        guard isActive else {
            restoreDefaultsAfterUITestsIfNeeded()
            return
        }
        backUpDefaultsIfNeeded()

        // The argument domain is volatile and searched first, so these values win over
        // saved ones and disappear when the app quits.
        let defaults = UserDefaults.standard
        var overrides = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        overrides.merge([
            // Open on Home.
            LaunchTabPreference.defaultsKey: LaunchTabPreference.home.rawValue,
            // Every Home card visible.
            "homeCardHidden": "[]",
            "homeTodayVisibilityMigratedV1": true,
            // The search bar above the cards, which the Minimal layout turns off.
            "homeQuickSearchVisible": true,
            // No tips or permission prompts in the way.
            "contextualTipsEnabled": false,
            "didRequestNotifications": true,
            // The reader opens normally rather than in Focus Mode.
            "focusReadingEnabled": false
        ]) { _, test in test }
        defaults.setVolatileDomain(overrides, forName: UserDefaults.argumentDomain)
    }

    // MARK: - Settings backup

    // Stats, settings, and widget copies live in UserDefaults, which can't be swapped for a
    // test store. Instead, the first UI test launch saves both domains, and the next normal
    // launch puts them back before anything reads them, so nothing a test changed lingers or
    // later syncs to the person's other devices.

    private static let appGroupID = AppIdentifiers.appGroup
    private static let standardDomainKey = "standard"
    private static let appGroupDomainKey = "appGroup"

    private static var backupURL: URL {
        URL.applicationSupportDirectory.appending(path: "UITestDefaultsBackup.plist")
    }

    private static var standardDomainName: String? { Bundle.main.bundleIdentifier }

    /// Saves the person's settings, unless an earlier test launch already did. A later
    /// test launch must keep the first backup, since by then settings hold test changes.
    private static func backUpDefaultsIfNeeded() {
        guard !FileManager.default.fileExists(atPath: backupURL.path()) else { return }
        var backup: [String: Any] = [:]
        if let name = standardDomainName {
            backup[standardDomainKey] = UserDefaults.standard.persistentDomain(forName: name) ?? [:]
        }
        backup[appGroupDomainKey] = UserDefaults(suiteName: appGroupID)?.persistentDomain(forName: appGroupID) ?? [:]
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: backup, format: .binary, options: 0)
            try data.write(to: backupURL, options: .atomic)
        } catch {
            logger.error("Couldn't back up settings before UI tests: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Puts back the settings saved before a UI test run, then removes the backup.
    private static func restoreDefaultsAfterUITestsIfNeeded() {
        guard let data = try? Data(contentsOf: backupURL) else { return }
        guard let backup = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            logger.error("Discarding an unreadable UI test settings backup.")
            try? FileManager.default.removeItem(at: backupURL)
            return
        }
        if let name = standardDomainName, let domain = backup[standardDomainKey] as? [String: Any] {
            UserDefaults.standard.setPersistentDomain(domain, forName: name)
        }
        if let domain = backup[appGroupDomainKey] as? [String: Any] {
            UserDefaults(suiteName: appGroupID)?.setPersistentDomain(domain, forName: appGroupID)
        }
        try? FileManager.default.removeItem(at: backupURL)
    }
}

/// The iCloud key-value store the app syncs through. During UI tests it's an in-memory
/// stand-in, so a test run never reads or changes the person's synced stats and settings.
nonisolated enum CloudKeyValueStore {
    static let shared: NSUbiquitousKeyValueStore = UITestSupport.isActive
        ? InMemoryUbiquitousKeyValueStore()
        : .default
}

/// Keeps values in memory and never talks to iCloud. It posts no change notifications, so
/// sync behaves as if the iCloud store were empty.
nonisolated final class InMemoryUbiquitousKeyValueStore: NSUbiquitousKeyValueStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    override func object(forKey aKey: String) -> Any? {
        lock.withLock { values[aKey] }
    }

    override func set(_ anObject: Any?, forKey aKey: String) {
        lock.withLock { values[aKey] = anObject }
    }

    override func removeObject(forKey aKey: String) {
        lock.withLock { _ = values.removeValue(forKey: aKey) }
    }

    override func string(forKey aKey: String) -> String? { object(forKey: aKey) as? String }
    override func array(forKey aKey: String) -> [Any]? { object(forKey: aKey) as? [Any] }
    override func dictionary(forKey aKey: String) -> [String: Any]? { object(forKey: aKey) as? [String: Any] }
    override func data(forKey aKey: String) -> Data? { object(forKey: aKey) as? Data }
    override func longLong(forKey aKey: String) -> Int64 { (object(forKey: aKey) as? NSNumber)?.int64Value ?? 0 }
    override func double(forKey aKey: String) -> Double { (object(forKey: aKey) as? NSNumber)?.doubleValue ?? 0 }
    override func bool(forKey aKey: String) -> Bool { (object(forKey: aKey) as? NSNumber)?.boolValue ?? false }

    override func set(_ aString: String?, forKey aKey: String) { set(aString as Any?, forKey: aKey) }
    override func set(_ aData: Data?, forKey aKey: String) { set(aData as Any?, forKey: aKey) }
    override func set(_ anArray: [Any]?, forKey aKey: String) { set(anArray as Any?, forKey: aKey) }
    override func set(_ aDictionary: [String: Any]?, forKey aKey: String) { set(aDictionary as Any?, forKey: aKey) }
    override func set(_ value: Int64, forKey aKey: String) { set(NSNumber(value: value) as Any?, forKey: aKey) }
    override func set(_ value: Double, forKey aKey: String) { set(NSNumber(value: value) as Any?, forKey: aKey) }
    override func set(_ value: Bool, forKey aKey: String) { set(NSNumber(value: value) as Any?, forKey: aKey) }

    override var dictionaryRepresentation: [String: Any] {
        lock.withLock { values }
    }

    override func synchronize() -> Bool { true }
}
