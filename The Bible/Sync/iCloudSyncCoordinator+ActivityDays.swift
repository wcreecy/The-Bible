import Foundation

/// Days read and prayed (`ActivityDayStore`): `readingDaysV1` and `prayerDaysV1`.
///
/// Each is one shared key holding every device's days. Merging is a union, so any device can
/// publish the merged copy without undoing another's, and nothing is ever counted twice.
/// Each value is stamped with its reset epoch (`ResetStampedValue`), reading or prayer.
@MainActor
extension iCloudSyncCoordinator {
    static var activityDayKeys: [String] { ActivityKind.allCases.map(\.daysKey) }

    // Local -> KVS
    /// Publishes this device's days merged with the cloud's, if the cloud copy lacks any.
    /// Returns whether it published.
    @discardableResult
    func mirrorActivityDaysToKVS(_ key: String) -> Bool {
        guard let kind = ActivityKind(daysKey: key) else { return false }
        catchUpOnReset(kind.resetScope, seenIn: key)
        let store = ActivityDayStore.store(for: kind)
        // Nil when missing or from before the latest reset; either way this device's copy
        // replaces it.
        let remote = decode(scopedData(forKey: key), as: ActivityDayRecord.self)
        store.merge(remote ?? ActivityDayRecord())
        let merged = store.load()
        guard !merged.isEmpty, merged != remote,
              let data = try? BibleStatsStore.encoder.encode(merged) else { return false }
        setScopedData(data, forKey: key)
        return true
    }

    // KVS -> Local
    func mergeActivityDaysIncoming(forKey key: String) {
        guard let kind = ActivityKind(daysKey: key) else { return }
        if catchUpOnReset(kind.resetScope, seenIn: key) {
            ActivityDayStore.store(for: kind).clearLocal()
        }
        // The union goes back out when this device had days the cloud copy didn't.
        if mirrorActivityDaysToKVS(key) {
            enqueueKeyForSync(key)
        }
    }
}
