import Foundation
@testable import Bible

/// iCloud key-value storage as the server holds it, shared by simulated devices.
///
/// Each `SimulatedDevice` has its own settings and its own local copy of the store. While a
/// device is active (`run`), `SyncStorage` points the app's real stats stores and the real
/// `iCloudSyncCoordinator` at that device, so tests exercise the shipping merge code. Devices
/// only see each other's changes when they `sync`, which makes offline edits, delayed
/// delivery, and duplicate delivery easy to arrange.
///
/// Tests using it must be synchronous and serialized: the app's stores are shared, and the
/// storage switch must not be interleaved with other main-actor work.
@MainActor
final class SimulatedICloud {
    /// The latest upload for each key. Tests may seed it with what an older app version uploaded.
    var server: [String: Any] = [:]
    private(set) var devices: [SimulatedDevice] = []

    func addDevice(_ name: String) -> SimulatedDevice {
        let device = SimulatedDevice(name: name, iCloud: self)
        devices.append(device)
        return device
    }

    /// A new device set up from `source`'s backup: it starts with a copy of that device's
    /// settings, but it's different hardware, so its vendor ID differs.
    func addDevice(_ name: String, restoredFrom source: SimulatedDevice) -> SimulatedDevice {
        let device = addDevice(name)
        device.restoreSettings(from: source)
        return device
    }

    /// Syncs every online device until nothing changes. Returns the number of rounds it
    /// took, or nil when the devices keep rewriting each other's values and never settle.
    @discardableResult
    func settle(maximumRounds: Int = 10) -> Int? {
        for round in 1...maximumRounds {
            let before = server
            var delivered = false
            for device in devices where device.isOnline {
                delivered = device.sync() || delivered
            }
            if !delivered && Self.same(before, server) { return round }
        }
        return nil
    }

    /// Removes every simulated device's settings. Call when the test ends.
    func tearDown() {
        for device in devices {
            device.removeStorage()
        }
        devices.removeAll()
        server.removeAll()
    }

    fileprivate static func same(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case let (lhs?, rhs?): (lhs as? NSObject)?.isEqual(rhs) ?? false
        default: false
        }
    }

    private static func same(_ lhs: [String: Any], _ rhs: [String: Any]) -> Bool {
        Set(lhs.keys) == Set(rhs.keys) && lhs.allSatisfy { same($0.value, rhs[$0.key]) }
    }
}

@MainActor
final class SimulatedDevice {
    let name: String
    /// When false, the device keeps working locally but neither uploads nor downloads.
    var isOnline = true

    private unowned let iCloud: SimulatedICloud
    private let suiteName: String
    private let appGroupSuiteName: String
    private let defaults: UserDefaults
    private let appGroupDefaults: UserDefaults
    private let cloud = InMemoryUbiquitousKeyValueStore()
    /// What `identifierForVendor` returns on this device.
    private let vendorID = UUID().uuidString
    /// The server's values as of this device's last sync, to tell its own changes apart.
    private var lastSynced: [String: Any] = [:]

    fileprivate init(name: String, iCloud: SimulatedICloud) {
        self.name = name
        self.iCloud = iCloud
        let id = UUID().uuidString
        suiteName = "SyncHarness.\(name).\(id)"
        appGroupSuiteName = "SyncHarness.\(name).group.\(id)"
        defaults = UserDefaults(suiteName: suiteName) ?? .standard
        appGroupDefaults = UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    }

    /// Runs `body` as this device: the app's stats stores and the sync coordinator read and
    /// write this device's settings and its copy of iCloud storage.
    @discardableResult
    func run<T>(_ body: () throws -> T) rethrows -> T {
        let saved = (
            SyncStorage.defaults,
            SyncStorage.cloud,
            SyncStorage.appGroupDefaults,
            SyncStorage.clearLocalReadingSessions,
            SyncStorage.vendorIdentifier
        )
        SyncStorage.defaults = defaults
        SyncStorage.vendorIdentifier = { [vendorID] in vendorID }
        SyncStorage.cloud = cloud
        SyncStorage.appGroupDefaults = appGroupDefaults
        SyncStorage.clearLocalReadingSessions = { [defaults] in
            defaults.removeObject(forKey: iCloudSyncCoordinator.sessionKeys[0])
        }
        BibleStatsStore.shared.resetCaches()
        defer {
            SyncStorage.defaults = saved.0
            SyncStorage.cloud = saved.1
            SyncStorage.appGroupDefaults = saved.2
            SyncStorage.clearLocalReadingSessions = saved.3
            SyncStorage.vendorIdentifier = saved.4
            BibleStatsStore.shared.resetCaches()
        }
        return try body()
    }

    /// Does something on this device, then publishes its reading and prayer records to its
    /// copy of iCloud storage, as the app does after each change. (The app's own push waits
    /// for the launch download, which the harness doesn't simulate.)
    func act(_ body: () -> Void) {
        run {
            body()
            let coordinator = iCloudSyncCoordinator.shared
            let keys = iCloudSyncCoordinator.bibleStatsKeys
                + iCloudSyncCoordinator.sessionKeys
                + iCloudSyncCoordinator.prayerStatsKeys
                + iCloudSyncCoordinator.deviceLedgerSharedKeys
            for key in keys {
                coordinator.mirrorLocalKeyToKVS(key)
            }
        }
    }

    /// Uploads this device's changes, then downloads everyone else's and delivers them as
    /// iCloud would. Returns whether anything was delivered.
    @discardableResult
    func sync() -> Bool {
        guard isOnline else { return false }

        // Upload: values this device changed since its last sync. The latest writer wins.
        let local = cloud.dictionaryRepresentation
        for key in Set(local.keys).union(lastSynced.keys)
        where !SimulatedICloud.same(local[key], lastSynced[key]) {
            iCloud.server[key] = local[key]
        }

        // Download: everything that now differs from the server.
        var changed: [String] = []
        for key in Set(iCloud.server.keys).union(cloud.dictionaryRepresentation.keys)
        where !SimulatedICloud.same(iCloud.server[key], cloud.object(forKey: key)) {
            if let value = iCloud.server[key] {
                cloud.set(value, forKey: key)
            } else {
                cloud.removeObject(forKey: key)
            }
            changed.append(key)
        }
        lastSynced = iCloud.server

        guard !changed.isEmpty else { return false }
        deliver(changed)
        return true
    }

    /// Delivers changed keys to this device's coordinator, as iCloud's change notification
    /// does. Calling it again with the same keys simulates a duplicate delivery.
    func deliver(_ keys: [String]) {
        run {
            iCloudSyncCoordinator.shared.handleKVSExternalChange(Notification(
                name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: cloud,
                userInfo: [
                    NSUbiquitousKeyValueStoreChangeReasonKey: NSUbiquitousKeyValueStoreServerChange,
                    NSUbiquitousKeyValueStoreChangedKeysKey: keys
                ]
            ))
        }
    }

    fileprivate func restoreSettings(from source: SimulatedDevice) {
        for (key, value) in source.defaults.persistentDomain(forName: source.suiteName) ?? [:] {
            defaults.set(value, forKey: key)
        }
    }

    fileprivate func removeStorage() {
        defaults.removePersistentDomain(forName: suiteName)
        appGroupDefaults.removePersistentDomain(forName: appGroupSuiteName)
    }
}
