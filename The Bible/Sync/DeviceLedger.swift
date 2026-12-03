import Foundation

/// One device's record in a stats area that syncs per device.
protocol DeviceLedgerRecord: Codable, Equatable {
    /// The device's full installation ID, which its entries are filed under when merged.
    var installation: String { get }
    /// When this device last recorded something here. Records unchanged for a year are retired.
    var updated: Date { get set }
    var isEmpty: Bool { get }
}

/// Seconds filed under the device that recorded them, in three levels with the device last:
/// day, book, device for reading; kind of time, day, device for prayer and study. Merged
/// copies, the retired record, and the shared keys older versions write all use it.
typealias DeviceLedgerEntries = [String: [String: [String: Int]]]

/// A stats area that syncs as one iCloud key per device: reading, or prayer and study time.
///
/// With one shared key, every device merged what it received and published the result
/// again, so devices kept rewriting each other's copies, and every day's entry repeated
/// each device's 36-character ID. Here each device writes only its own key, nobody
/// republishes, and the ID appears once per device. Readers file each record's entries
/// under its installation ID and merge by maximum, so the same entry found in two places,
/// such as a record and the retired record, is never counted twice.
///
/// Each record holds the device's whole retained history. The retired record holds what
/// no record does: devices unused for a year, versions that only wrote the shared keys, and
/// history from before per-device time, which belongs to no device.
///
/// The shared keys: older versions still write them. The migration release merged them but
/// never wrote them, and left out of its records what they already held. Current versions
/// still merge them, since a migration-release device may be the one that retires, but the
/// retiring device folds what only they hold into the retired record and removes them from
/// iCloud, again each time an older version uploads one.
@MainActor
protocol DeviceLedgerArea {
    associatedtype Record: DeviceLedgerRecord

    var keyPrefix: String { get }
    var scope: StatsResetScope { get }
    /// This device's record as last published. Local only.
    var publishedRecordKey: String { get }
    /// The keys older versions share for this area. The local copies of the same names stay;
    /// a change to one publishes this device's record.
    var sharedKeys: [String] { get }
    /// IDs entries are filed under that no device owns, such as history imported from the
    /// totals versions before per-device time kept. No record covers them, so they stay in
    /// the retired record once it has them.
    var unownedDevices: Set<String> { get }

    /// This device's record: all of its own entries in the retained history.
    func ownRecord(installation: String, updated: Date) -> Record
    /// A record's entries, filed under its device.
    func entries(in record: Record) -> DeviceLedgerEntries
    /// What a shared key's value holds.
    func entries(inShared data: Data, forKey key: String) -> DeviceLedgerEntries
    /// Adds another device's entries to this device's copy.
    func merge(_ entries: DeviceLedgerEntries)
    /// Drops days the area's archives already cover.
    func trimmed(_ entries: DeviceLedgerEntries) -> DeviceLedgerEntries
    /// Refreshes the area after a reset made on another device was applied here.
    func resetWasApplied()
}

extension DeviceLedgerArea {
    /// Records from devices unused for a year are folded into this one, so a deleted or
    /// replaced install doesn't keep its own key.
    var retiredKey: String { keyPrefix + "retired" }

    var unownedDevices: Set<String> { [] }

    func isKey(_ key: String) -> Bool { key.hasPrefix(keyPrefix) }

    func isSharedKey(_ key: String) -> Bool { sharedKeys.contains(key) }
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

    /// The shared keys older versions write, in both areas. They're among the fixed keys,
    /// so local changes to them publish this device's record and cloud changes to them are
    /// merged and folded into the retired record.
    static let deviceLedgerSharedKeys = readingLedger.sharedKeys + timeLedger.sharedKeys

    /// A device's record or a retired record, in either area.
    static func isDeviceLedgerKey(_ key: String) -> Bool {
        readingLedger.isKey(key) || timeLedger.isKey(key)
    }

    static func isDeviceLedgerSharedKey(_ key: String) -> Bool {
        readingLedger.isSharedKey(key) || timeLedger.isSharedKey(key)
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

    /// Adds another device's record, the retired record, or a shared key to this device's
    /// copy. Other devices' entries are never published in return.
    func mergeLedgerIncoming<Area: DeviceLedgerArea>(_ area: Area, forKey key: String) {
        if catchUpOnReset(area.scope, seenIn: key) {
            area.resetWasApplied()
        }
        // This device's own record only ever comes back as it wrote it.
        guard key != ownLedgerKey(in: area) else { return }
        let data = scopedData(forKey: key)
        if area.isSharedKey(key) {
            // Merged only, never written. A removed key is merged too, in effect: the retired
            // record now holds what it did. Either way the history that belongs to no device
            // may have moved, so this device's record is published again below.
            if let data {
                area.merge(area.entries(inShared: data, forKey: key))
            }
        } else if key == area.retiredKey {
            guard let data, let retired = decode(data, as: DeviceLedgerEntries.self) else { return }
            area.merge(retired)
        } else {
            guard let data, let record = decode(data, as: Area.Record.self) else { return }
            area.merge(area.entries(in: record))
        }
        // Merging can turn older local history into entries only this device can publish.
        publishOwnLedger(area)
    }

    /// The retired record, plus every shared key an older version has written since the
    /// latest reset: what's kept for everyone rather than in one device's record.
    func entriesKeptForEveryone<Area: DeviceLedgerArea>(in area: Area) -> DeviceLedgerEntries {
        var kept = scopedData(forKey: area.retiredKey).flatMap { decode($0, as: DeviceLedgerEntries.self) } ?? [:]
        for key in area.sharedKeys {
            guard let data = scopedData(forKey: key) else { continue }
            kept = mergeContributionMap(local: kept, remote: area.entries(inShared: data, forKey: key))
        }
        return kept
    }

    /// Keeps the retired record holding exactly what no device's record does, then removes
    /// the keys it replaces:
    /// - records unchanged for a year are folded in;
    /// - the shared keys older versions write are folded in, as each one arrives;
    /// - history that belongs to no device is copied in from the records that carry it;
    /// - entries a device's record now covers (the same or more seconds under the same ID)
    ///   are dropped, so space comes back as devices update and publish their whole history.
    ///
    /// Copying an entry that a record also holds is harmless, since entries merge by
    /// maximum, so an entry only ever leaves iCloud once another copy of it is there.
    /// Records and shared keys from before the latest reset are removed without folding.
    ///
    /// Only the active device with the lowest key does this, so two devices don't overwrite
    /// each other's retired record.
    func retireInactiveLedgers<Area: DeviceLedgerArea>(_ area: Area, now: Date = Date()) {
        let ownKey = ownLedgerKey(in: area)
        var activeKeys: Set<String> = [ownKey]
        var active: [Area.Record] = []
        var inactive: [(key: String, record: Area.Record)] = []
        var stale: [String] = []

        for key in kvs.dictionaryRepresentation.keys where area.isKey(key) && key != area.retiredKey {
            if hasStaleScopedValue(forKey: key) {
                stale.append(key)
                continue
            }
            guard let data = scopedData(forKey: key),
                  let record = decode(data, as: Area.Record.self) else { continue }
            if key == ownKey || now.timeIntervalSince(record.updated) < Self.deviceLedgerInactivityInterval {
                activeKeys.insert(key)
                active.append(record)
            } else {
                inactive.append((key, record))
            }
        }
        var shared: [(key: String, data: Data)] = []
        for key in area.sharedKeys {
            if hasStaleScopedValue(forKey: key) {
                stale.append(key)
            } else if let data = scopedData(forKey: key) {
                shared.append((key, data))
            }
        }
        guard activeKeys.min() == ownKey else { return }

        let current = scopedData(forKey: area.retiredKey).flatMap { decode($0, as: DeviceLedgerEntries.self) } ?? [:]
        var retired = current
        for ledger in inactive {
            retired = mergeContributionMap(local: retired, remote: area.entries(in: ledger.record))
        }
        for value in shared {
            retired = mergeContributionMap(local: retired, remote: area.entries(inShared: value.data, forKey: value.key))
        }
        var covered: DeviceLedgerEntries = [:]
        for record in active {
            let entries = area.entries(in: record)
            covered = mergeContributionMap(local: covered, remote: entries)
            retired = mergeContributionMap(local: retired, remote: Self.entries(entries, filedUnder: area.unownedDevices))
        }
        retired = Self.entries(area.trimmed(retired), notCoveredBy: covered, keeping: area.unownedDevices)

        // The retired record is written, and merged here, before the keys it replaces go,
        // so nothing is dropped.
        if retired != current {
            if retired.isEmpty {
                kvs.removeObject(forKey: area.retiredKey)
            } else {
                guard let data = try? BibleStatsStore.encoder.encode(retired) else { return }
                setScopedData(data, forKey: area.retiredKey)
                mergeLedgerIncoming(area, forKey: area.retiredKey)
            }
        }
        let removed = inactive.map(\.key) + shared.map(\.key) + stale
        for key in removed {
            kvs.removeObject(forKey: key)
        }
        if retired != current || !removed.isEmpty {
            requestSynchronize()
        }
    }

    /// The entries filed under any of `devices`.
    private static func entries(_ entries: DeviceLedgerEntries, filedUnder devices: Set<String>) -> DeviceLedgerEntries {
        guard !devices.isEmpty else { return [:] }
        return entries.compactMapValues { inner in
            let kept = inner.compactMapValues { byDevice in
                let kept = byDevice.filter { devices.contains($0.key) }
                return kept.isEmpty ? nil : kept
            }
            return kept.isEmpty ? nil : kept
        }
    }

    /// `entries` without those `covered` holds with as many seconds or more, except entries
    /// filed under `kept`. Empty days and books are dropped too.
    private static func entries(
        _ entries: DeviceLedgerEntries,
        notCoveredBy covered: DeviceLedgerEntries,
        keeping kept: Set<String>
    ) -> DeviceLedgerEntries {
        var result: DeviceLedgerEntries = [:]
        for (outer, inner) in entries {
            for (middle, byDevice) in inner {
                for (device, seconds) in byDevice where seconds > 0 {
                    guard kept.contains(device) || seconds > (covered[outer]?[middle]?[device] ?? 0) else { continue }
                    result[outer, default: [:]][middle, default: [:]][device] = seconds
                }
            }
        }
        return result
    }

    /// Removes every device's record in an area from iCloud, and the shared keys older
    /// versions write, for a reset. An older version may still upload one afterward; that
    /// copy predates the reset, so the retiring device removes it without counting it.
    func removeAllLedgers<Area: DeviceLedgerArea>(_ area: Area) {
        for key in kvs.dictionaryRepresentation.keys where area.isKey(key) {
            kvs.removeObject(forKey: key)
        }
        for key in area.sharedKeys {
            kvs.removeObject(forKey: key)
        }
    }

    /// Routes a changed record or shared key to its area.
    func mergeDeviceLedgerIncoming(forKey key: String) {
        if Self.readingLedger.isKey(key) || Self.readingLedger.isSharedKey(key) {
            mergeLedgerIncoming(Self.readingLedger, forKey: key)
        } else if Self.timeLedger.isKey(key) || Self.timeLedger.isSharedKey(key) {
            mergeLedgerIncoming(Self.timeLedger, forKey: key)
        }
    }

    /// Publishes this device's record after a local change to one of its area's keys.
    func publishOwnDeviceLedger(forKey key: String) {
        if Self.readingLedger.isSharedKey(key) {
            catchUpOnReset(.reading, seenIn: key)
            publishOwnLedger(Self.readingLedger)
        } else if Self.timeLedger.isSharedKey(key) {
            catchUpOnReset(.prayer, seenIn: key)
            publishOwnLedger(Self.timeLedger)
        }
    }

    func retireInactiveDeviceLedgers() {
        retireInactiveLedgers(Self.readingLedger)
        retireInactiveLedgers(Self.timeLedger)
    }
}
