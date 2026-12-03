import Foundation

/// One device's record in a stats area that syncs per device.
protocol DeviceLedgerRecord: Codable, Equatable {
    /// The device's full installation ID, which its entries are filed under when merged.
    var installation: String { get }
    /// When this device last recorded something here. Records unchanged for a year are retired.
    var updated: Date { get set }
    var isEmpty: Bool { get }
}

/// A stats area that syncs as one iCloud key per device: reading, or prayer and study time.
///
/// With one shared key, every device merged what it received and published the result
/// again, so devices kept rewriting each other's copies, and every day's entry repeated
/// each device's 36-character ID. Here each device writes only its own key, nobody
/// republishes, and the ID appears once per device. Readers file each record's entries
/// under its installation ID and merge by maximum, so the same entry found in two places,
/// such as a record and the retired record, is never counted twice.
///
/// Migration: for one release, devices still merge the area's shared keys, which older
/// versions keep writing, but never write them, so older versions stop receiving other
/// devices' time until they update. A device's record carries only the entries the shared
/// keys lack, so the two together use about the space the shared keys did.
///
/// Next release: records carry their full history, the retiring device folds the shared
/// keys' remaining entries (devices that never updated) into the retired record, and the
/// shared keys are removed from iCloud.
@MainActor
protocol DeviceLedgerArea {
    associatedtype Record: DeviceLedgerRecord
    /// Records folded from retired devices, in the area's merged layout, keyed by device.
    associatedtype Retired: Codable & Equatable

    var keyPrefix: String { get }
    var scope: StatsResetScope { get }
    /// This device's record as last published. Local only.
    var publishedRecordKey: String { get }
    var emptyRetired: Retired { get }

    /// This device's record: its own entries that the shared keys don't already hold.
    func ownRecord(installation: String, updated: Date) -> Record
    /// Adds another device's entries to this device's copy.
    func merge(_ record: Record)
    func merge(retired: Retired)
    func folding(_ record: Record, into retired: Retired) -> Retired
    /// Drops days the area's archives already cover.
    func trimmed(_ retired: Retired) -> Retired
    /// Refreshes the area after a reset made on another device was applied here.
    func resetWasApplied()
}

extension DeviceLedgerArea {
    /// Records from devices unused for a year are folded into this one, so a deleted or
    /// replaced install doesn't keep its own key.
    var retiredKey: String { keyPrefix + "retired" }

    func isKey(_ key: String) -> Bool { key.hasPrefix(keyPrefix) }
}

extension DeviceLedgerRecord {
    /// The part of an installation ID used in a record's key: 8 hex digits, which is plenty
    /// to tell apart one person's devices.
    static func shortID(for installation: String) -> String {
        String(installation.filter { $0 != "-" }.prefix(8))
    }
}

extension iCloudSyncCoordinator {
    static let deviceLedgerInactivityInterval: TimeInterval = 365 * 24 * 60 * 60

    static let readingLedger = ReadingLedgerArea()
    static let timeLedger = TimeLedgerArea()

    static func isDeviceLedgerKey(_ key: String) -> Bool {
        readingLedger.isKey(key) || timeLedger.isKey(key)
    }

    func ownLedgerKey<Area: DeviceLedgerArea>(in area: Area) -> String {
        area.keyPrefix + ReadingLedgerRecord.shortID(for: BibleStatsStore.shared.installationID)
    }

    /// Publishes this device's record if it changed.
    func publishOwnLedger<Area: DeviceLedgerArea>(_ area: Area, now: Date = Date()) {
        let installation = BibleStatsStore.shared.installationID
        let key = ownLedgerKey(in: area)
        let isPublished = scopedData(forKey: key) != nil
        var record = area.ownRecord(installation: installation, updated: now)
        guard !record.isEmpty || isPublished else { return }

        if let previous = decode(defaults.data(forKey: area.publishedRecordKey), as: Area.Record.self),
           previous.installation == installation {
            var unchanged = previous
            unchanged.updated = now
            if unchanged == record {
                record.updated = previous.updated
                // Another device retired this record after a year without changes; its
                // entries are in the retired record, so it stays retired until this device
                // records something new.
                if !isPublished && now.timeIntervalSince(previous.updated) >= Self.deviceLedgerInactivityInterval {
                    return
                }
            }
        }

        guard let data = try? BibleStatsStore.encoder.encode(record) else { return }
        defaults.set(data, forKey: area.publishedRecordKey)
        if data != scopedData(forKey: key) {
            setScopedData(data, forKey: key)
            requestSynchronize()
        }
    }

    /// Adds another device's record, or the retired record, to this device's copy. Other
    /// devices' entries are never published in return.
    func mergeLedgerIncoming<Area: DeviceLedgerArea>(_ area: Area, forKey key: String) {
        if catchUpOnReset(area.scope, seenIn: key) {
            area.resetWasApplied()
        }
        // This device's own record only ever comes back as it wrote it.
        guard key != ownLedgerKey(in: area), let data = scopedData(forKey: key) else { return }
        if key == area.retiredKey {
            guard let retired = decode(data, as: Area.Retired.self) else { return }
            area.merge(retired: retired)
        } else {
            guard let record = decode(data, as: Area.Record.self) else { return }
            area.merge(record)
        }
        // Merging can turn older local history into entries only this device can publish.
        publishOwnLedger(area)
    }

    /// Folds records unchanged for a year into the retired record and removes their keys,
    /// along with records from before the latest reset. Totals don't change: the retired
    /// record holds the same entries under the same IDs.
    ///
    /// Only the active device with the lowest key does this, so two devices don't overwrite
    /// each other's retired record.
    func retireInactiveLedgers<Area: DeviceLedgerArea>(_ area: Area, now: Date = Date()) {
        let ownKey = ownLedgerKey(in: area)
        var activeKeys: Set<String> = [ownKey]
        var inactive: [(key: String, record: Area.Record)] = []
        var stale: [String] = []

        for key in kvs.dictionaryRepresentation.keys where area.isKey(key) {
            guard key != ownKey, key != area.retiredKey else { continue }
            if hasStaleScopedValue(forKey: key) {
                stale.append(key)
                continue
            }
            guard let data = scopedData(forKey: key),
                  let record = decode(data, as: Area.Record.self) else { continue }
            if now.timeIntervalSince(record.updated) < Self.deviceLedgerInactivityInterval {
                activeKeys.insert(key)
            } else {
                inactive.append((key, record))
            }
        }
        guard !(inactive.isEmpty && stale.isEmpty), activeKeys.min() == ownKey else { return }

        if !inactive.isEmpty {
            var retired = scopedData(forKey: area.retiredKey)
                .flatMap { decode($0, as: Area.Retired.self) } ?? area.emptyRetired
            for ledger in inactive {
                retired = area.folding(ledger.record, into: retired)
            }
            // The retired record is written, and merged here, before the old keys go, so
            // nothing is dropped.
            guard let data = try? BibleStatsStore.encoder.encode(area.trimmed(retired)) else { return }
            setScopedData(data, forKey: area.retiredKey)
            mergeLedgerIncoming(area, forKey: area.retiredKey)
        }
        for key in inactive.map(\.key) + stale {
            kvs.removeObject(forKey: key)
        }
        requestSynchronize()
    }

    /// Removes every device's record in an area from iCloud, for a reset.
    func removeAllLedgers<Area: DeviceLedgerArea>(_ area: Area) {
        for key in kvs.dictionaryRepresentation.keys where area.isKey(key) {
            kvs.removeObject(forKey: key)
        }
    }

    /// Routes a changed record to its area.
    func mergeDeviceLedgerIncoming(forKey key: String) {
        if Self.readingLedger.isKey(key) {
            mergeLedgerIncoming(Self.readingLedger, forKey: key)
        } else if Self.timeLedger.isKey(key) {
            mergeLedgerIncoming(Self.timeLedger, forKey: key)
        }
    }

    func retireInactiveDeviceLedgers() {
        retireInactiveLedgers(Self.readingLedger)
        retireInactiveLedgers(Self.timeLedger)
    }
}
