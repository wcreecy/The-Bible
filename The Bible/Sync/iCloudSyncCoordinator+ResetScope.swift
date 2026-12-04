import Foundation

/// The stats a reset epoch clears together: reading stats and sessions, or prayer, study
/// timer, and Study Bible time.
enum StatsResetScope: CaseIterable {
    case reading
    case prayer
}

/// A synced reading or prayer value, stamped with the reset epoch it was written after.
///
/// Without the stamp, a device catching up on a reset can't tell old values from new ones,
/// so it used to delete the shared keys, and with them anything another device had already
/// recorded since the reset. With it, values written before the reset are simply ignored,
/// and fresh ones are kept.
enum ResetStampedValue {
    static let epochField = "resetEpoch"
    static let payloadField = "payload"

    enum Reading: Equatable {
        /// Nothing in iCloud.
        case missing
        /// Written after the reset this device has seen.
        case current(Data)
        /// Written before a reset this device has seen; ignore it.
        case stale
        /// Written after a reset this device hasn't applied yet, which proves that reset.
        case newerReset(epoch: Double, payload: Data)
    }

    /// The cloud value as `kvs.object(forKey:)` returns it.
    ///
    /// Values from before stamping are bare `Data`. They're accepted only while no reset has
    /// ever been seen, as they always were; after a reset there's no telling whether they
    /// predate it, so they're ignored until a device that has the data republishes it stamped.
    static func read(_ object: Any?, currentEpoch: Double) -> Reading {
        if let data = object as? Data {
            return currentEpoch > 0 ? .stale : .current(data)
        }
        guard let stamped = object as? [String: Any],
              let payload = stamped[payloadField] as? Data else { return .missing }
        let epoch = (stamped[epochField] as? NSNumber)?.doubleValue ?? 0
        if epoch > currentEpoch {
            return .newerReset(epoch: epoch, payload: payload)
        }
        return epoch == currentEpoch ? .current(payload) : .stale
    }

    static func make(_ data: Data, epoch: Double) -> [String: Any] {
        [epochField: epoch, payloadField: data]
    }
}

extension iCloudSyncCoordinator {
    private func resetEpochKVSKey(for scope: StatsResetScope) -> String {
        switch scope {
        case .reading: bibleStatsResetEpochKVSKey
        case .prayer: prayerStatsResetEpochKVSKey
        }
    }

    private func lastSeenEpochKey(for scope: StatsResetScope) -> String {
        switch scope {
        case .reading: bibleStatsLastSeenEpochLocalKey
        case .prayer: prayerStatsLastSeenEpochLocalKey
        }
    }

    /// Which reset clears a key, or nil when no reset epoch covers it.
    func resetScope(forKey key: String) -> StatsResetScope? {
        if Self.bibleStatsKeys.contains(key) || Self.sessionKeys.contains(key)
            || Self.readingLedger.isKey(key) || Self.readingLedger.isSharedKey(key) {
            return .reading
        }
        if Self.prayerStatsKeys.contains(key) || Self.timeLedger.isKey(key) || Self.timeLedger.isSharedKey(key) {
            return .prayer
        }
        return nil
    }

    /// Records a new reset in iCloud and on this device, and returns its epoch. See
    /// `KVSSyncLifecyclePolicy.nextResetEpoch` for why it isn't simply the current time.
    @discardableResult
    func beginReset(epochKVSKey: String, lastSeenEpochKey: String) -> Double {
        let epoch = KVSSyncLifecyclePolicy.nextResetEpoch(
            now: Date().timeIntervalSince1970,
            lastSeenEpoch: defaults.double(forKey: lastSeenEpochKey),
            remoteEpoch: kvs.double(forKey: epochKVSKey)
        )
        kvs.set(epoch, forKey: epochKVSKey)
        defaults.set(epoch, forKey: lastSeenEpochKey)
        return epoch
    }

    /// The most recent reset this device has applied.
    func currentResetEpoch(_ scope: StatsResetScope) -> Double {
        defaults.double(forKey: lastSeenEpochKey(for: scope))
    }

    /// Applies a reset another device made that this one hasn't yet. The proof is the reset
    /// epoch key or, if that hasn't arrived, a value stamped with a newer epoch. Call before
    /// reading or writing a key, so this device never merges or republishes data the reset
    /// deleted. Returns whether a reset was applied.
    @discardableResult
    func catchUpOnReset(_ scope: StatsResetScope, seenIn key: String? = nil) -> Bool {
        var epoch = kvs.double(forKey: resetEpochKVSKey(for: scope))
        if let key, case .newerReset(let stampedEpoch, _) = ResetStampedValue.read(
            kvs.object(forKey: key),
            currentEpoch: currentResetEpoch(scope)
        ) {
            epoch = max(epoch, stampedEpoch)
        }
        guard KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: epoch, lastSeenEpoch: currentResetEpoch(scope)) else {
            return false
        }
        // Clear only this device's copy. The cloud values are left alone: ones from before
        // the reset are ignored by their stamp, and ones from after it are another device's
        // new activity, which must survive.
        switch scope {
        case .reading:
            SyncStorage.clearLocalReadingSessions()
            BibleStatsStore.shared.clearAllLocal()
            for key in Self.bibleStatsKeys + Self.sessionKeys {
                defaults.removeObject(forKey: tsKey(for: key))
            }
            if let shared = SyncStorage.appGroupDefaults {
                for key in Self.lastReadWidgetKeys {
                    shared.removeObject(forKey: key)
                }
            }
        case .prayer:
            clearPrayerStatsLocally()
        }
        defaults.set(epoch, forKey: lastSeenEpochKey(for: scope))
        // Found through one key's stamp, before the epoch key arrived: merge every key now,
        // so the activity recorded since the reset is all back before this device publishes.
        if key != nil {
            DispatchQueue.main.async { [weak self] in
                self?.reconcileAllKeysFromKVS()
            }
        }
        return true
    }

    /// The cloud value for a reset-scoped key, or nil when it's missing or predates the
    /// latest reset. Call `catchUpOnReset` first.
    func scopedData(forKey key: String) -> Data? {
        guard let scope = resetScope(forKey: key) else { return kvs.data(forKey: key) }
        switch ResetStampedValue.read(kvs.object(forKey: key), currentEpoch: currentResetEpoch(scope)) {
        case .current(let data): return data
        case .missing, .stale, .newerReset: return nil
        }
    }

    /// Whether iCloud holds a value for this key that predates the latest reset, which this
    /// device's own copy should replace.
    func hasStaleScopedValue(forKey key: String) -> Bool {
        guard let scope = resetScope(forKey: key) else { return false }
        return ResetStampedValue.read(kvs.object(forKey: key), currentEpoch: currentResetEpoch(scope)) == .stale
    }

    /// Publishes a reset-scoped value, stamped with the latest reset this device has applied.
    func setScopedData(_ data: Data, forKey key: String) {
        guard let scope = resetScope(forKey: key) else {
            kvs.set(data, forKey: key)
            return
        }
        kvs.set(ResetStampedValue.make(data, epoch: currentResetEpoch(scope)), forKey: key)
    }
}
