import Foundation

/// Resetting prayer days. The days themselves sync as `prayerDaysV1` (see
/// `iCloudSyncCoordinator+ActivityDays`), stamped with the prayer reset epoch.
///
/// Older versions kept prayer, study timer, and Study Bible time under the same epoch. Their
/// keys are only read, to bring that history in as days (`LegacyStatsImporter`), and a reset
/// leaves them in iCloud: the new epoch already keeps them out, and an older version would
/// only write them again.
@MainActor
extension iCloudSyncCoordinator {
    /// Clears prayer days on every device. The reset epoch tells other devices to clear their
    /// copies, so none of them can restore the deleted days.
    func resetAllPrayerDays() {
        // The new epoch comes first, so anything published from here on is stamped with it.
        beginReset(epochKVSKey: prayerStatsResetEpochKVSKey, lastSeenEpochKey: prayerStatsLastSeenEpochLocalKey)

        clearPrayerStatsLocally()
        // Nothing can have been recorded since this reset yet, so the cloud copy is old.
        kvs.removeObject(forKey: ActivityKind.prayer.daysKey)

        let _ = Task.detached {
            CloudKeyValueStore.shared.synchronize()
            await MainActor.run {
                iCloudSyncCoordinator.shared.lastPushDate = Date()
            }
        }
    }

    /// Clears prayer days on this device only, with the time older versions kept here.
    func clearPrayerStatsLocally() {
        ActivityDayStore.prayer.clearLocal()
        for key in Self.retiredLocalPrayerKeys {
            defaults.removeObject(forKey: key)
        }
        // Sessions in progress must not count the deleted time toward a day again.
        let clearedAt = Date()
        PrayerTimerController.shared.prayerStatsWereCleared(at: clearedAt)
        PrayerSessionClock.statsClearedAt = clearedAt
    }

    /// Prayer, study timer, and Study Bible time older versions kept on this device.
    private static let retiredLocalPrayerKeys = [
        "prayerContributionsV1", "prayerLastSessionV1", "prayerHistoryArchiveV1",
        "studyContributionsV1", "studyLastSessionV1", "studyHistoryArchiveV1",
        "studyTimeContributionsV1", "studyTimeHistoryArchiveV1",
        "prayerDailySecondsV1", "prayerLastSessionSeconds",
        AppStorageKey.timeLedgerPublishedV1
    ]
}
