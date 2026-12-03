import Foundation

/// One device's reading time, as it publishes it to iCloud. See `DeviceLedgerArea`.
struct ReadingLedgerRecord: DeviceLedgerRecord {
    var installation: String
    var updated: Date
    /// Seconds per book per day, recorded on this device.
    var days: [String: [String: Int]]
    /// History from a version before per-device contributions, which this device holds
    /// and the shared record doesn't. Absent on most devices.
    var legacy: [String: [String: Int]]? = nil

    var isEmpty: Bool { days.isEmpty && (legacy ?? [:]).isEmpty }

    /// The entries in the layout of the merged contributions.
    var contributions: BibleStatsStore.ReadingContributions {
        var result: BibleStatsStore.ReadingContributions = [:]
        for (device, days) in [(installation, days), (BibleStatsStore.legacyContributionDevice, legacy ?? [:])] {
            for (day, books) in days {
                for (book, seconds) in books where seconds > 0 {
                    result[day, default: [:]][book, default: [:]][device] = seconds
                }
            }
        }
        return result
    }
}

/// Reading time, synced as one record per device. The shared record older versions write,
/// `readingTimeContributionsV2`, is still merged for one release.
struct ReadingLedgerArea: DeviceLedgerArea {
    let keyPrefix = "readingLedger_v1_"
    let scope = StatsResetScope.reading
    let publishedRecordKey = BibleStatsStore.Defaults.keyReadingLedgerPublished
    let emptyRetired: BibleStatsStore.ReadingContributions = [:]

    private var coordinator: iCloudSyncCoordinator { .shared }
    private var store: BibleStatsStore { .shared }

    func ownRecord(installation: String, updated: Date) -> ReadingLedgerRecord {
        let contributions = store.loadReadingContributions()
        // Entries the shared record already has don't need publishing again. Current
        // versions no longer write it, so it never loses them.
        let shared = coordinator.scopedData(forKey: BibleStatsStore.Defaults.keyReadingContributions)
            .flatMap { coordinator.decode($0, as: BibleStatsStore.ReadingContributions.self) } ?? [:]

        func unpublished(by device: String) -> [String: [String: Int]] {
            var result: [String: [String: Int]] = [:]
            for (day, books) in contributions {
                for (book, devices) in books {
                    guard let seconds = devices[device], seconds > (shared[day]?[book]?[device] ?? 0) else { continue }
                    result[day, default: [:]][book] = seconds
                }
            }
            return result
        }

        let legacy = unpublished(by: BibleStatsStore.legacyContributionDevice)
        return ReadingLedgerRecord(
            installation: installation,
            updated: updated,
            days: unpublished(by: installation),
            legacy: legacy.isEmpty ? nil : legacy
        )
    }

    func merge(_ record: ReadingLedgerRecord) {
        merge(retired: record.contributions)
    }

    func merge(retired: BibleStatsStore.ReadingContributions) {
        // On a device updated from a version before contributions, loading them turns its
        // older history into the "legacy" entries, which only it can publish.
        let local = store.loadReadingContributions()
        // Days the archive already covers are dropped, so they aren't counted again.
        let merged = store.compactedContributions(coordinator.mergeContributionMap(local: local, remote: retired))
        if merged != local {
            store.saveReadingContributionsFromSync(merged)
        }
    }

    func folding(_ record: ReadingLedgerRecord, into retired: BibleStatsStore.ReadingContributions) -> BibleStatsStore.ReadingContributions {
        coordinator.mergeContributionMap(local: retired, remote: record.contributions)
    }

    func trimmed(_ retired: BibleStatsStore.ReadingContributions) -> BibleStatsStore.ReadingContributions {
        let cutoff = store.loadReadingHistoryArchive()?.cutoff ?? ""
        return retired.filter { !StatsHistoryRetention.isBeforeCutoff($0.key, cutoff: cutoff) }
    }

    func resetWasApplied() {
        store.resetCaches()
        AppDataChanges.shared.bibleStatsChanged()
    }
}

extension iCloudSyncCoordinator {
    static var readingLedgerKeyPrefix: String { readingLedger.keyPrefix }
    static var retiredReadingLedgerKey: String { readingLedger.retiredKey }

    static func isReadingLedgerKey(_ key: String) -> Bool {
        readingLedger.isKey(key)
    }

    func publishOwnReadingLedger() {
        publishOwnLedger(Self.readingLedger)
    }
}
