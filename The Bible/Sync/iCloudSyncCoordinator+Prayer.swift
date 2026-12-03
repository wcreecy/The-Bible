import Foundation

/// Prayer and study timer stats sync. Each kind has its own set of keys.
///
/// - `prayerContributionsV1` / `studyContributionsV1`: JSON `[day: [device: seconds]]`.
///   Each device only adds to its own entries, so copies merge by keeping the larger value
///   per day and device.
/// - `prayerLastSessionV1` / `studyLastSessionV1`: JSON `{ seconds, endedAt }`. The most
///   recent session wins.
/// - `prayerHistoryArchiveV1` / `studyHistoryArchiveV1`: JSON `DailyTimeArchive`, the days
///   older than the retention cutoff. Merged by maximum; days it covers are dropped from the
///   per-day records, so a device that hasn't compacted yet can't add them back.
///
/// - `studyTimeContributionsV1` / `studyTimeHistoryArchiveV1`: Study Bible time
///   (`StudyTimeTracker`), in the same forms and merged the same way.
///
/// Each is stamped with the prayer reset epoch it was written after (`ResetStampedValue`),
/// so a reset clears them everywhere without losing time recorded after it.
@MainActor
extension iCloudSyncCoordinator {
    static var prayerStatsKeys: [String] {
        PrayerTimerKind.allCases.flatMap { [$0.contributionsKey, $0.lastSessionKey, $0.archiveKey] }
            + [StudyTimeTracker.contributionsKey, StudyTimeTracker.archiveKey]
    }

    /// A synced time record and how to read and write its local per-day copy.
    private struct TimeRecord {
        let history: DailyTimeHistory
        let load: () -> DailyTimeArchive.Contributions
        let save: (DailyTimeArchive.Contributions) -> Void
    }

    private func timeRecord(owningKey key: String) -> TimeRecord? {
        if key == StudyTimeTracker.contributionsKey || key == StudyTimeTracker.archiveKey {
            let tracker = StudyTimeTracker.shared
            return TimeRecord(history: tracker.history, load: tracker.loadContributions, save: tracker.saveContributions)
        }
        guard let store = PrayerStatsStore.store(owningKey: key), key != store.lastSessionKey else { return nil }
        return TimeRecord(history: store.history, load: store.loadContributions, save: store.saveContributions)
    }

    /// Folds prayer, study timer, and Study Bible days older than the retention cutoff into
    /// their archives. Run after merging, so each archive is built from every device's days.
    func compactTimeHistoryIfNeeded() {
        PrayerStatsStore.all.forEach { $0.compactHistoryIfNeeded() }
        StudyTimeTracker.shared.compactHistoryIfNeeded()
    }

    // Local -> KVS
    func mirrorPrayerStatsKeyToKVS(_ key: String) {
        catchUpOnReset(.prayer, seenIn: key)
        if let record = timeRecord(owningKey: key) {
            if key == record.history.archiveKey {
                mergeTimeArchive(record)
            } else {
                publishTimeContributions(record)
            }
            return
        }

        guard let store = PrayerStatsStore.store(owningKey: key), key == store.lastSessionKey else { return }
        let remote = decode(scopedData(forKey: key), as: PrayerStatsStore.LastSession.self)
        guard let newest = PrayerStatsStore.newer(store.loadLastSession(), remote),
              newest != remote,
              let data = try? JSONEncoder().encode(newest) else { return }
        setScopedData(data, forKey: key)
    }

    // KVS -> Local
    func mergePrayerStatsIncoming(forKey key: String) {
        var changedLocally = catchUpOnReset(.prayer, seenIn: key)
        // A value from before the latest reset is replaced with this device's copy, or an
        // out-of-date upload could hide time recorded since the reset.
        if hasStaleScopedValue(forKey: key) {
            mirrorPrayerStatsKeyToKVS(key)
            enqueueKeyForSync(key)
        }

        if let record = timeRecord(owningKey: key) {
            if key == record.history.archiveKey {
                changedLocally = mergeTimeArchive(record)
            } else {
                changedLocally = mergeIncomingTimeContributions(record)
            }
        } else if let store = PrayerStatsStore.store(owningKey: key), key == store.lastSessionKey {
            guard let remote = decode(scopedData(forKey: key), as: PrayerStatsStore.LastSession.self) else {
                if changedLocally { AppDataChanges.shared.prayerStatsChanged() }
                return
            }
            let local = store.loadLastSession()
            let newest = PrayerStatsStore.newer(local, remote)
            if let newest, newest != local {
                store.saveLastSession(newest)
                changedLocally = true
            }
            if let newest, newest != remote, let data = try? JSONEncoder().encode(newest) {
                setScopedData(data, forKey: key)
                enqueueKeyForSync(key)
            }
        }

        // Study Bible time posts its own change when saved.
        if changedLocally, StudyTimeTracker.contributionsKey != key, StudyTimeTracker.archiveKey != key {
            AppDataChanges.shared.prayerStatsChanged()
        }
    }

    /// Publishes the union of this device's and the cloud's per-day records, so entries only
    /// another device has written are kept.
    private func publishTimeContributions(_ record: TimeRecord) {
        let key = record.history.contributionsKey
        let remote = decode(scopedData(forKey: key), as: DailyTimeArchive.Contributions.self) ?? [:]
        let merged = record.history.dropArchivedDays(from: PrayerStatsStore.merged(record.load(), remote))
        // An empty result still replaces a cloud copy that only held archived days, or one
        // from before the latest reset.
        guard merged != remote || hasStaleScopedValue(forKey: key),
              let data = try? JSONEncoder().encode(merged) else { return }
        setScopedData(data, forKey: key)
    }

    /// Merges the cloud's per-day records into this device's. Returns whether the local copy
    /// changed.
    private func mergeIncomingTimeContributions(_ record: TimeRecord) -> Bool {
        let key = record.history.contributionsKey
        guard let remote = decode(scopedData(forKey: key), as: DailyTimeArchive.Contributions.self) else { return false }
        let local = record.load()
        let merged = record.history.dropArchivedDays(from: PrayerStatsStore.merged(local, remote))
        let changed = merged != local
        if changed {
            record.save(merged)
        }
        // This device had entries the cloud copy lacked; republish the union.
        if merged != remote, let data = try? JSONEncoder().encode(merged) {
            setScopedData(data, forKey: key)
            enqueueKeyForSync(key)
        }
        return changed
    }

    /// Merges this device's archive with the cloud's, folding local days the merged cutoff
    /// now covers, and publishes the result if the cloud copy lacked anything. Returns
    /// whether local data changed.
    @discardableResult
    private func mergeTimeArchive(_ record: TimeRecord) -> Bool {
        let key = record.history.archiveKey
        let local = record.history.loadArchive()
        guard let remote = decode(scopedData(forKey: key), as: DailyTimeArchive.self), !remote.isEmpty else {
            // Nothing in the cloud since the latest reset; publish this device's archive, if it has one.
            if let local, let data = try? JSONEncoder().encode(local) {
                setScopedData(data, forKey: key)
            }
            return false
        }

        var contributions = record.load()
        let before = contributions
        let merged = record.history.mergeIncomingArchive(remote, contributions: &contributions)
        if contributions != before {
            record.save(contributions)
            // Republish without the folded days, which shrinks the cloud copy.
            publishTimeContributions(record)
            enqueueKeyForSync(record.history.contributionsKey)
        }
        if merged != remote, let data = try? JSONEncoder().encode(merged) {
            setScopedData(data, forKey: key)
            enqueueKeyForSync(key)
        }
        return merged != local || contributions != before
    }

    /// Clears prayer, study timer, and Study Bible time on every device. The reset epoch tells
    /// other devices to clear their copies, so none of them can restore the deleted time.
    func resetAllPrayerAndStudyTime() {
        // The new epoch comes first, so anything published from here on is stamped with it.
        let now = Date().timeIntervalSince1970
        kvs.set(now, forKey: prayerStatsResetEpochKVSKey)
        defaults.set(now, forKey: prayerStatsLastSeenEpochLocalKey)

        clearPrayerStatsLocally()
        // Nothing can have been recorded since this reset yet, so the cloud copies are all
        // old. Removing them frees the space.
        for key in Self.prayerStatsKeys {
            kvs.removeObject(forKey: key)
        }

        let _ = Task.detached {
            CloudKeyValueStore.shared.synchronize()
            await MainActor.run {
                iCloudSyncCoordinator.shared.lastPushDate = Date()
            }
        }
    }

    /// Clears prayer, study timer, and Study Bible time on this device only.
    func clearPrayerStatsLocally() {
        PrayerStatsStore.all.forEach { $0.clearLocal() }
        // Sessions in progress must not record the deleted time again when they end.
        let clearedAt = Date()
        PrayerTimerController.shared.prayerStatsWereCleared(at: clearedAt)
        PrayerSessionClock.statsClearedAt = clearedAt
        StudyTimeTracker.shared.clearAll()
    }
}
