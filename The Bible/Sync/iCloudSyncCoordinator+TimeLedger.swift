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
/// three. Their shared per-day records are still merged for one release. Archives and the
/// last session stay shared: each is one small value, merged by maximum or newest.
struct TimeLedgerArea: DeviceLedgerArea {
    /// Retired devices' seconds per day per device, for each kind of time.
    typealias Retired = [String: DailyTimeArchive.Contributions]

    let keyPrefix = "timeLedger_v1_"
    let scope = StatsResetScope.prayer
    let publishedRecordKey = AppStorageKey.timeLedgerPublishedV1
    let emptyRetired: Retired = [:]

    private var coordinator: iCloudSyncCoordinator { .shared }

    func ownRecord(installation: String, updated: Date) -> TimeLedgerRecord {
        var records: [String: [String: Int]] = [:]
        for kind in coordinator.timeRecords {
            let key = kind.history.contributionsKey
            // Entries the shared record already has don't need publishing again.
            let shared = coordinator.scopedData(forKey: key)
                .flatMap { coordinator.decode($0, as: DailyTimeArchive.Contributions.self) } ?? [:]
            var days: [String: Int] = [:]
            for (day, devices) in kind.load() {
                guard let seconds = devices[installation], seconds > (shared[day]?[installation] ?? 0) else { continue }
                days[day] = seconds
            }
            if !days.isEmpty {
                records[key] = days
            }
        }
        return TimeLedgerRecord(installation: installation, updated: updated, records: records)
    }

    func merge(_ record: TimeLedgerRecord) {
        merge(retired: record.records.mapValues { days in
            days.mapValues { [record.installation: $0] }
        })
    }

    func merge(retired: Retired) {
        var changed = false
        for (key, incoming) in retired {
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

    func folding(_ record: TimeLedgerRecord, into retired: Retired) -> Retired {
        var result = retired
        for (key, days) in record.records {
            result[key] = PrayerStatsStore.merged(result[key] ?? [:], days.mapValues { [record.installation: $0] })
        }
        return result
    }

    func trimmed(_ retired: Retired) -> Retired {
        var result: Retired = [:]
        for (key, contributions) in retired {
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
