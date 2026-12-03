import Foundation

/// One device's reading time, as it publishes it to iCloud. See `DeviceLedgerArea`.
struct ReadingLedgerRecord: DeviceLedgerRecord {
    var installation: String
    var updated: Date
    /// Seconds per book per day, recorded on this device.
    var days: [String: [String: Int]]
    /// History from a version before per-device contributions that this device holds and
    /// that isn't yet kept for everyone, in the retired record or a shared key. It belongs
    /// to no device, so once the retiring device copies it into the retired record, it
    /// leaves here. Absent on most devices.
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

/// Reading time, synced as one record per device. See `DeviceLedgerArea` for how the
/// shared keys older versions write are retired.
struct ReadingLedgerArea: DeviceLedgerArea {
    let keyPrefix = "readingLedger_v1_"
    let scope = StatsResetScope.reading
    let publishedRecordKey = BibleStatsStore.Defaults.keyReadingLedgerPublished
    /// Per-device reading, and the totals versions before it kept. Current versions compute
    /// those totals from contributions, so only the per-day, per-book totals hold anything
    /// to keep: they're filed as legacy history, as a device updated from those versions
    /// files its own.
    let sharedKeys = [
        BibleStatsStore.Defaults.keyReadingContributions,
        BibleStatsStore.Defaults.keyTotals,
        BibleStatsStore.Defaults.keyDailyTotals,
        BibleStatsStore.Defaults.keyDailyTotalsByBook
    ]
    let unownedDevices: Set<String> = [BibleStatsStore.legacyContributionDevice]

    private var coordinator: iCloudSyncCoordinator { .shared }
    private var store: BibleStatsStore { .shared }

    func ownRecord(installation: String, updated: Date) -> ReadingLedgerRecord {
        let legacyDevice = BibleStatsStore.legacyContributionDevice
        // Every device that merged legacy history holds it, so each would republish it.
        // Only what isn't already kept for everyone is published.
        let kept = coordinator.entriesKeptForEveryone(in: self)
        var days: [String: [String: Int]] = [:]
        var legacy: [String: [String: Int]] = [:]
        for (day, books) in store.loadReadingContributions() {
            for (book, devices) in books {
                if let seconds = devices[installation], seconds > 0 {
                    days[day, default: [:]][book] = seconds
                }
                if let seconds = devices[legacyDevice], seconds > (kept[day]?[book]?[legacyDevice] ?? 0) {
                    legacy[day, default: [:]][book] = seconds
                }
            }
        }
        return ReadingLedgerRecord(
            installation: installation,
            updated: updated,
            days: days,
            legacy: legacy.isEmpty ? nil : legacy
        )
    }

    func entries(in record: ReadingLedgerRecord) -> DeviceLedgerEntries {
        record.contributions
    }

    func entries(inShared data: Data, forKey key: String) -> DeviceLedgerEntries {
        switch key {
        case BibleStatsStore.Defaults.keyReadingContributions:
            return coordinator.decode(data, as: BibleStatsStore.ReadingContributions.self) ?? [:]
        case BibleStatsStore.Defaults.keyDailyTotalsByBook:
            let totals = coordinator.decode(data, as: [String: [String: Int]].self) ?? [:]
            return totals.mapValues { books in
                books.compactMapValues { $0 > 0 ? [BibleStatsStore.legacyContributionDevice: $0] : nil }
            }
        default:
            return [:]
        }
    }

    func merge(_ entries: DeviceLedgerEntries) {
        // On a device updated from a version before contributions, loading them turns its
        // older history into the "legacy" entries, which only it can publish.
        let local = store.loadReadingContributions()
        // Days the archive already covers are dropped, so they aren't counted again.
        let merged = store.compactedContributions(coordinator.mergeContributionMap(local: local, remote: entries))
        if merged != local {
            store.saveReadingContributionsFromSync(merged)
        }
    }

    func trimmed(_ entries: DeviceLedgerEntries) -> DeviceLedgerEntries {
        let cutoff = store.loadReadingHistoryArchive()?.cutoff ?? ""
        return entries.filter { !StatsHistoryRetention.isBeforeCutoff($0.key, cutoff: cutoff) }
    }

    func resetWasApplied() {
        store.resetCaches()
        AppDataChanges.shared.bibleStatsChanged()
    }
}

extension iCloudSyncCoordinator {
    static var readingLedgerKeyPrefix: String { readingLedger.keyPrefix }
    static var retiredReadingLedgerKey: String { readingLedger.retiredKey }

    func publishOwnReadingLedger() {
        publishOwnLedger(Self.readingLedger)
    }
}
