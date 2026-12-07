import Foundation

/// One Book Order streak as it travels in iCloud: its value and when it last changed.
struct BookOrderStreakEntry: Codable, Equatable {
    var value: Int
    /// When the streak last changed, as its `__ts__` timestamp records it; 0 if never stamped.
    var updated: Double

    /// Whether this entry replaces `other` in a merge: the later change wins, and the
    /// higher value on a tie, as when each streak synced as its own key.
    func isNewer(than other: BookOrderStreakEntry) -> Bool {
        updated > other.updated || (updated == other.updated && value > other.value)
    }
}

/// Book Order's streaks, synced together as one iCloud key.
///
/// Book Order keeps a current and best streak for every mode, section, and difficulty:
/// about 330 names (`bookOrderPersistentStreakKeys`). Synced one key each, most with a
/// `__ts__` timestamp beside it, they took most of iCloud's 1,024-key limit. On the device
/// they keep their own names, which `PersistentGameStreak` reads; in iCloud they travel in
/// `bookOrderStreaksKVSKey`, which holds only streaks that have been above 0.
///
/// Versions before this one write the separate keys. They're still merged when they
/// arrive, but never written or removed: an older version uploads a removed key again, so
/// removing them would go back and forth with every older device. Remove them from iCloud
/// once no device runs a version that writes them.
@MainActor
extension iCloudSyncCoordinator {
    typealias BookOrderStreaks = [String: BookOrderStreakEntry]

    static let bookOrderStreaksKVSKey = "bookorderStreaks_v1"
    static let bookOrderStreakKeySet = Set(bookOrderPersistentStreakKeys)

    /// The last value read from iCloud, decoded. A background push publishes each of the
    /// streaks in turn, and most of the time none has changed.
    private static var cachedBookOrderStreaks: (data: Data, streaks: BookOrderStreaks)?

    private static let bookOrderStreaksEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    func cloudBookOrderStreaks() -> BookOrderStreaks {
        guard let data = kvs.data(forKey: Self.bookOrderStreaksKVSKey) else { return [:] }
        if let cached = Self.cachedBookOrderStreaks, cached.data == data {
            return cached.streaks
        }
        let streaks = decode(data, as: BookOrderStreaks.self) ?? [:]
        Self.cachedBookOrderStreaks = (data, streaks)
        return streaks
    }

    /// This device's copy of a streak, or nil if it was never saved here.
    private func localBookOrderStreak(_ key: String) -> BookOrderStreakEntry? {
        guard defaults.object(forKey: key) != nil else { return nil }
        return BookOrderStreakEntry(value: max(0, defaults.integer(forKey: key)), updated: readLocalTimestamp(for: key))
    }

    private func saveLocalBookOrderStreak(_ entry: BookOrderStreakEntry, forKey key: String) {
        defaults.set(entry.value, forKey: key)
        defaults.set(entry.updated, forKey: tsKey(for: key))
    }

    /// Publishes this device's streaks under `keys` where they're newer than iCloud's. A
    /// streak that isn't in iCloud and is 0 here is left out, since a missing one reads as 0.
    func publishBookOrderStreaks<S: Sequence>(_ keys: S) where S.Element == String {
        let current = cloudBookOrderStreaks()
        var streaks = current
        for key in keys {
            guard let local = localBookOrderStreak(key) else { continue }
            if let entry = streaks[key] {
                guard local.isNewer(than: entry) else { continue }
            } else if local.value == 0 {
                continue
            }
            streaks[key] = local
        }
        guard streaks != current,
              let data = try? Self.bookOrderStreaksEncoder.encode(streaks) else { return }
        kvs.set(data, forKey: Self.bookOrderStreaksKVSKey)
        Self.cachedBookOrderStreaks = (data, streaks)
        requestSynchronize()
    }

    /// Adopts the streaks in iCloud that are newer than this device's, and publishes the
    /// ones newer here.
    func mergeBookOrderStreaksIncoming() {
        // Removed by a reset, whose epoch clears this device's streaks.
        guard kvs.object(forKey: Self.bookOrderStreaksKVSKey) != nil else { return }
        var changed = false
        var newerHere: [String] = []
        for (key, entry) in cloudBookOrderStreaks() where Self.bookOrderStreakKeySet.contains(key) {
            let local = localBookOrderStreak(key)
            if local.map({ entry.isNewer(than: $0) }) ?? true {
                saveLocalBookOrderStreak(entry, forKey: key)
                changed = true
            } else if let local, local.isNewer(than: entry) {
                newerHere.append(key)
            }
        }
        if changed {
            AppDataChanges.shared.gameStatsChanged()
        }
        if !newerHere.isEmpty {
            publishBookOrderStreaks(newerHere)
        }
    }

    /// Merges a streak an older version uploaded as its own key, then publishes it with the
    /// rest if it's newer. The key itself is left alone (see above).
    func mergeLegacyBookOrderStreakIncoming(forKey key: String) {
        guard kvs.object(forKey: key) != nil else { return }
        let remote = BookOrderStreakEntry(
            value: max(0, Int(kvs.longLong(forKey: key))),
            updated: readRemoteTimestamp(for: key)
        )
        if localBookOrderStreak(key).map({ remote.isNewer(than: $0) }) ?? true {
            saveLocalBookOrderStreak(remote, forKey: key)
            AppDataChanges.shared.gameStatsChanged()
        }
        publishBookOrderStreaks([key])
    }
}
