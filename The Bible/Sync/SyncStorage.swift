import Foundation
#if canImport(UIKit)
import UIKit
#endif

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
    static var appGroupDefaults: UserDefaults? = UserDefaults(suiteName: AppIdentifiers.appGroup)
    /// Clears this device's reading sessions. Sessions persist through their own store, so a
    /// test replaces this to clear just the simulated device's copy.
    static var clearLocalReadingSessions: () -> Void = { ReadingSessionsStore.shared.clearAll() }
    /// This device's `identifierForVendor`, which differs on every device and isn't restored
    /// from backups. Nil when the system can't provide it yet, such as just after a restart.
    static var vendorIdentifier: () -> String? = {
        #if canImport(UIKit)
        UIDevice.current.identifierForVendor?.uuidString
        #else
        nil
        #endif
    }
}
