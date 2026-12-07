import Foundation

/// One game record as it travels in iCloud: its value and when it last changed.
struct GameRecordEntry: Codable, Equatable {
    var value: Int
    /// When the record last changed on the device that saved it, as its `__ts__` timestamp
    /// records it; 0 if never stamped. Only current streaks merge by it.
    var updated: Double

    // Short names: there can be a few hundred entries.
    private enum CodingKeys: String, CodingKey {
        case value = "v"
        case updated = "t"
    }
}

/// How two copies of a game record merge.
enum GameRecordKind {
    /// A current streak: the later change wins, so a broken streak replaces an older,
    /// longer one.
    case latest
    /// A best streak or best score: the higher wins.
    case highest
    /// A best time: the faster wins. Zero means no time.
    case fastest

    /// Whether `entry` replaces `other` in a merge. Equal records keep `other`, except that
    /// a current streak changed at the same moment keeps the higher value, so every device
    /// settles on the same one.
    func prefers(_ entry: GameRecordEntry, over other: GameRecordEntry) -> Bool {
        switch self {
        case .latest:
            entry.updated > other.updated || (entry.updated == other.updated && entry.value > other.value)
        case .highest:
            entry.value > other.value
        case .fastest:
            GameBestTime.merged(entry.value, other.value) != other.value
        }
    }
}

/// Game records (every game's streaks, best scores, and best times), synced together as
/// one iCloud key.
///
/// There's one record per game, mode, section, and difficulty: several hundred names
/// (`allPersistentStreakKeys`). Synced one key each, most with a `__ts__` timestamp beside
/// it, they took most of iCloud's 1,024-key limit. On the device they keep their own names,
/// which the games read; in iCloud they travel in `gameRecordsKVSKey`, which holds only
/// records that have been above 0.
///
/// Versions before this one write each record as its own key. Each launch, once the first
/// download is in, those keys are merged and removed (`sweepRetiredGameRecordKeys`). An
/// older version may upload some again; they're merged as they arrive but only removed at
/// the next launch, never in reply, so the two versions don't keep undoing each other.
@MainActor
extension iCloudSyncCoordinator {
    typealias GameRecords = [String: GameRecordEntry]

    static let gameRecordsKVSKey = "gameRecords_v1"
    static let gameRecordKeySet = Set(allPersistentStreakKeys)

    /// Book Order's streaks as an unreleased build synced them. Every device that wrote it
    /// still has its streaks, so it's removed without merging.
    private static let unreleasedBookOrderStreaksKVSKey = "bookorderStreaks_v1"

    private static let highestRecordKeySet = Set(
        gameBestScoreKeys + allPersistentStreakKeys.filter { $0.contains("BestStreak") }
    )

    static func gameRecordKind(forKey key: String) -> GameRecordKind {
        if GameBestTime.keySet.contains(key) { return .fastest }
        if highestRecordKeySet.contains(key) { return .highest }
        return .latest
    }

    /// The last value read from iCloud, decoded. A background push publishes each record
    /// in turn, and most of the time none has changed.
    private static var cachedGameRecords: (data: Data, records: GameRecords)?

    private static let gameRecordsEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    func cloudGameRecords() -> GameRecords {
        guard let data = kvs.data(forKey: Self.gameRecordsKVSKey) else { return [:] }
        if let cached = Self.cachedGameRecords, cached.data == data {
            return cached.records
        }
        let records = decode(data, as: GameRecords.self) ?? [:]
        Self.cachedGameRecords = (data, records)
        return records
    }

    /// This device's copy of a record, or nil if it was never saved here.
    private func localGameRecord(_ key: String) -> GameRecordEntry? {
        guard defaults.object(forKey: key) != nil else { return nil }
        return GameRecordEntry(value: max(0, defaults.integer(forKey: key)), updated: readLocalTimestamp(for: key))
    }

    /// Adopts `entry` here if it should replace this device's copy. A record missing here
    /// reads as 0, so a 0 is only adopted over a saved value.
    @discardableResult
    private func adoptGameRecord(_ entry: GameRecordEntry, forKey key: String) -> Bool {
        if let local = localGameRecord(key) {
            guard Self.gameRecordKind(forKey: key).prefers(entry, over: local) else { return false }
        } else if entry.value <= 0 {
            return false
        }
        defaults.set(entry.value, forKey: key)
        defaults.set(entry.updated, forKey: tsKey(for: key))
        return true
    }

    /// Publishes this device's records under `keys` where they should replace iCloud's. A
    /// record that isn't in iCloud and is 0 here is left out, since a missing one reads as 0.
    func publishGameRecords<S: Sequence>(_ keys: S) where S.Element == String {
        let current = cloudGameRecords()
        var records = current
        for key in keys {
            guard let local = localGameRecord(key) else { continue }
            if let entry = records[key] {
                guard Self.gameRecordKind(forKey: key).prefers(local, over: entry) else { continue }
            } else if local.value == 0 {
                continue
            }
            records[key] = local
        }
        guard records != current,
              let data = try? Self.gameRecordsEncoder.encode(records) else { return }
        kvs.set(data, forKey: Self.gameRecordsKVSKey)
        Self.cachedGameRecords = (data, records)
        requestSynchronize()
    }

    /// Adopts the records in iCloud that should replace this device's, and publishes the
    /// ones that should replace iCloud's.
    func mergeGameRecordsIncoming() {
        // Removed by a reset, whose epoch clears this device's records.
        guard kvs.object(forKey: Self.gameRecordsKVSKey) != nil else { return }
        var changed = false
        var betterHere: [String] = []
        for (key, entry) in cloudGameRecords() where Self.gameRecordKeySet.contains(key) {
            if adoptGameRecord(entry, forKey: key) {
                changed = true
            } else if let local = localGameRecord(key),
                      Self.gameRecordKind(forKey: key).prefers(local, over: entry) {
                betterHere.append(key)
            }
        }
        if changed {
            AppDataChanges.shared.gameStatsChanged()
        }
        if !betterHere.isEmpty {
            publishGameRecords(betterHere)
        }
    }

    /// Merges a record an older version uploaded as its own key and publishes it with the
    /// rest. The key stays until the next sweep (see above).
    func mergeRetiredGameRecordIncoming(forKey key: String) {
        guard mergeRetiredGameRecord(forKey: key) else { return }
        publishGameRecords([key])
    }

    /// Adopts a record's separate key if it's there. Returns whether it was.
    @discardableResult
    private func mergeRetiredGameRecord(forKey key: String) -> Bool {
        guard kvs.object(forKey: key) != nil else { return false }
        let entry = GameRecordEntry(
            value: max(0, Int(kvs.longLong(forKey: key))),
            updated: readRemoteTimestamp(for: key)
        )
        if adoptGameRecord(entry, forKey: key) {
            AppDataChanges.shared.gameStatsChanged()
        }
        return true
    }

    /// Moves the records older versions wrote as separate keys into the shared key, then
    /// removes those keys and their timestamps. Each record reaches the shared key before
    /// its own key goes, so none is lost.
    func sweepRetiredGameRecordKeys() {
        let stored = Set(kvs.dictionaryRepresentation.keys)
        let retired = Self.allPersistentStreakKeys.filter { stored.contains($0) || stored.contains(tsKey(for: $0)) }
        let hasUnreleased = stored.contains(Self.unreleasedBookOrderStreaksKVSKey)
        guard !retired.isEmpty || hasUnreleased else { return }

        for key in retired {
            mergeRetiredGameRecord(forKey: key)
        }
        publishGameRecords(Self.allPersistentStreakKeys)
        for key in retired {
            kvs.removeObject(forKey: key)
            kvs.removeObject(forKey: tsKey(for: key))
        }
        kvs.removeObject(forKey: Self.unreleasedBookOrderStreaksKVSKey)
        requestSynchronize()
    }
}
