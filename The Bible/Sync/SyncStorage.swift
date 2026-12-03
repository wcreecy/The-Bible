import Foundation

/// Where reading, prayer, and study stats and their iCloud sync keep their data.
///
/// The app always uses the standard settings, the shared iCloud key-value store, and the
/// widget app group. Multi-device sync tests point these at one simulated device at a time,
/// so the real merge code runs against isolated storage instead of the person's data.
@MainActor
enum SyncStorage {
    static var defaults: UserDefaults = .standard
    static var cloud: NSUbiquitousKeyValueStore = CloudKeyValueStore.shared
    /// The widgets' shared settings, where Last Read is mirrored.
    static var appGroupDefaults: UserDefaults? = UserDefaults(suiteName: "group.bible.app")
    /// Clears this device's reading sessions. Sessions persist through their own store, so a
    /// test replaces this to clear just the simulated device's copy.
    static var clearLocalReadingSessions: () -> Void = { ReadingSessionsStore.shared.clearAll() }
}
