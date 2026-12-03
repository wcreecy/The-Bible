import Foundation

/// One device's prayer, study timer, and Study Bible time, as it publishes it to iCloud.
/// See `DeviceLedgerArea`.
struct TimeLedgerRecord: DeviceLedgerRecord {
    var installation: String
    var updated: Date
    /// Seconds per day recorded on this device, for each kind of time, keyed by the
    /// kind's shared per-day record (such as `prayerContributionsV1`).
    var records: [String: [String: Int]]

    var isEmpty: Bool { records.values.allSatisfy(\.isEmpty) }
}

/// Prayer, study timer, and Study Bible time, synced as one record per device for all
/// three. See `DeviceLedgerArea` for how the shared per-day records older versions write
/// are retired. Archives and the last session stay shared: each is one small value, merged
/// by maximum or newest.
///
/// Entries are filed under the kind's shared per-day key, then day, then device.
struct TimeLedgerArea: DeviceLedgerArea {
    let keyPrefix = "timeLedger_v1_"
    let scope = StatsResetScope.prayer
    let publishedRecordKey = AppStorageKey.timeLedgerPublishedV1
    let sharedKeys = PrayerTimerKind.allCases.map(\.contributionsKey) + [StudyTimeTracker.contributionsKey]

    private var coordinator: iCloudSyncCoordinator { .shared }

    func ownRecord(installation: String, updated: Date) -> TimeLedgerRecord {
        var records: [String: [String: Int]] = [:]
        for kind in coordinator.timeRecords {
            let days = kind.load().compactMapValues { devices in
                devices[installation].flatMap { $0 > 0 ? $0 : nil }
            }
            if !days.isEmpty {
                records[kind.history.contributionsKey] = days
            }
        }
        return TimeLedgerRecord(installation: installation, updated: updated, records: records)
    }

    func entries(in record: TimeLedgerRecord) -> DeviceLedgerEntries {
        record.records.mapValues { days in
            days.mapValues { [record.installation: $0] }
        }
    }

    func entries(inShared data: Data, forKey key: String) -> DeviceLedgerEntries {
        guard let contributions = coordinator.decode(data, as: DailyTimeArchive.Contributions.self) else { return [:] }
        return [key: contributions]
    }

    func merge(_ entries: DeviceLedgerEntries) {
        var changed = false
        for (key, incoming) in entries {
            guard let kind = coordinator.timeRecord(owningKey: key), key == kind.history.contributionsKey else { continue }
            let local = kind.load()
            // Days the archive already covers are dropped, so they aren't counted again.
            let merged = kind.history.dropArchivedDays(from: PrayerStatsStore.merged(local, incoming))
            if merged != local {
                kind.save(merged)
                changed = true
            }
        }
        if changed {
            AppDataChanges.shared.prayerStatsChanged()
        }
    }

    func trimmed(_ entries: DeviceLedgerEntries) -> DeviceLedgerEntries {
        var result: DeviceLedgerEntries = [:]
        for (key, contributions) in entries {
            let history = coordinator.timeRecord(owningKey: key)?.history
            result[key] = history?.dropArchivedDays(from: contributions) ?? contributions
        }
        return result
    }

    func resetWasApplied() {
        AppDataChanges.shared.prayerStatsChanged()
    }
}

extension iCloudSyncCoordinator {
    static var timeLedgerKeyPrefix: String { timeLedger.keyPrefix }
    static var retiredTimeLedgerKey: String { timeLedger.retiredKey }

    func publishOwnTimeLedger() {
        publishOwnLedger(Self.timeLedger)
    }
}
