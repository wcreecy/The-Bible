import Foundation

/// Guided prayer sync. Prayer topics and lists sync through CloudKit with SwiftData, and the
/// day's suggestions are worked out from them the same way on every device. These keys carry
/// the rest:
///
/// - `prayerRemindersSyncV1`: JSON `PrayerRemindersDocument`. Copies merge reminder by
///   reminder (see `PrayerRemindersDocument.merged`), so the newest edit wins and deletions
///   stick. Whether reminders go off on a device stays with that device.
/// - `prayThroughSelection` (JSON `PrayThroughSelection`), `guidedPrayerPresets` (Bool), and
///   `prayerSessionTimeToListen` (Bool): what a guided session prays through, whether presets
///   open the prayer screen, and whether it has a quiet page before Amen. The most recent
///   change wins, by timestamp.
///
/// None of these are cleared by a stats reset.
@MainActor
extension iCloudSyncCoordinator {
    static var guidedPrayerPreferenceKeys: [String] {
        [AppStorageKey.prayThroughSelection, AppStorageKey.guidedPrayerPresets, AppStorageKey.prayerSessionTimeToListen]
    }

    static var guidedPrayerKeys: [String] {
        [PrayerReminderStore.syncKey] + guidedPrayerPreferenceKeys
    }

    // Local -> KVS
    func mirrorGuidedPrayerKeyToKVS(_ key: String) {
        if key == PrayerReminderStore.syncKey {
            // Publish the union, so reminders only another device has are kept.
            let local = PrayerReminderStore.shared.document
            let remote = decode(kvs.data(forKey: key), as: PrayerRemindersDocument.self)
            let merged = remote.map { PrayerRemindersDocument.merged(local, $0) } ?? local
            guard merged != remote, let data = try? JSONEncoder().encode(merged) else { return }
            kvs.set(data, forKey: key)
            return
        }

        guard Self.guidedPrayerPreferenceKeys.contains(key) else { return }
        // Only publish when this device made the most recent change, so a background push
        // doesn't overwrite a newer choice made on another device.
        let localTimestamp = readLocalTimestamp(for: key)
        let remoteTimestamp = readRemoteTimestamp(for: key)
        guard let local = defaults.object(forKey: key) else { return }
        let hasRemote = kvs.object(forKey: key) != nil
        guard localTimestamp > remoteTimestamp || !hasRemote else { return }
        if !(kvs.object(forKey: key) as AnyObject).isEqual(local) {
            kvs.set(local, forKey: key)
        }
        if localTimestamp > 0 {
            kvs.set(localTimestamp, forKey: tsKey(for: key))
        }
    }

    // KVS -> Local
    func mergeGuidedPrayerIncoming(forKey key: String) {
        if key == PrayerReminderStore.syncKey {
            guard let remote = decode(kvs.data(forKey: key), as: PrayerRemindersDocument.self) else { return }
            let merged = PrayerReminderStore.shared.merge(remote: remote)
            // This device had reminders or deletions the cloud copy lacked; republish.
            if merged != remote, let data = try? JSONEncoder().encode(merged) {
                kvs.set(data, forKey: key)
                enqueueKeyForSync(key)
            }
            return
        }

        guard Self.guidedPrayerPreferenceKeys.contains(key), let remote = kvs.object(forKey: key) else { return }
        let remoteTimestamp = readRemoteTimestamp(for: key)
        let localTimestamp = readLocalTimestamp(for: key)

        if remoteTimestamp > localTimestamp || (remoteTimestamp == 0 && localTimestamp == 0) {
            // @AppStorage views update on their own when the value changes.
            if !(defaults.object(forKey: key) as AnyObject).isEqual(remote) {
                defaults.set(remote, forKey: key)
            }
            if remoteTimestamp > 0 {
                defaults.set(remoteTimestamp, forKey: tsKey(for: key))
            }
        } else if localTimestamp > remoteTimestamp {
            // This device's choice is newer; republish it.
            mirrorGuidedPrayerKeyToKVS(key)
            enqueueKeyForSync(key)
        }
    }
}
